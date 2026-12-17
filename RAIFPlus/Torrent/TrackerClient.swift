import Foundation

/// Talks to HTTP(S) and UDP trackers and returns peers for one info hash.
/// Announces over all trackers in parallel and keeps whatever answers first.
struct TrackerClient {
    let infoHash: Data
    let peerID: Data
    let port: UInt16

    /// Left as a constant: these are the numbers real clients announce.
    private let uploaded: Int64 = 0
    private let downloaded: Int64 = 0
    private let left: Int64 = 16384

    func peers(from trackers: [String]) async -> [PeerAddress] {
        await withTaskGroup(of: [PeerAddress].self) { group in
            for tracker in trackers {
                group.addTask { await self.announce(to: tracker) }
            }
            var seen = Set<PeerAddress>()
            var result: [PeerAddress] = []
            for await list in group {
                for peer in list where seen.insert(peer).inserted {
                    result.append(peer)
                }
            }
            return result
        }
    }

    private func announce(to tracker: String) async -> [PeerAddress] {
        guard let url = URL(string: tracker) else { return [] }
        switch url.scheme?.lowercased() {
        case "udp":
            return await udpAnnounce(url)
        case "http", "https":
            return await httpAnnounce(url)
        default:
            return []
        }
    }

    // MARK: HTTP tracker

    private func httpAnnounce(_ url: URL) async -> [PeerAddress] {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [] }
        var items = components.queryItems ?? []
        items.append(contentsOf: [
            URLQueryItem(name: "info_hash", value: infoHash.percentEncoded),
            URLQueryItem(name: "peer_id", value: peerID.percentEncoded),
            URLQueryItem(name: "port", value: String(port)),
            URLQueryItem(name: "uploaded", value: String(uploaded)),
            URLQueryItem(name: "downloaded", value: String(downloaded)),
            URLQueryItem(name: "left", value: String(left)),
            URLQueryItem(name: "compact", value: "1")
        ])
        components.queryItems = items
        guard let announceURL = components.url else { return [] }

        var request = URLRequest(url: announceURL)
        request.timeoutInterval = 8
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let dict = Bencode.decode(data)?.dictValue,
              let peersValue = dict["peers"] else { return [] }

        if let blob = peersValue.dataValue {
            return Self.parseCompact(blob)
        }
        if let list = peersValue.listValue {
            return list.compactMap { entry in
                guard let dict = entry.dictValue,
                      let host = dict["ip"]?.stringValue,
                      let port = dict["port"]?.intValue,
                      let portValue = UInt16(exactly: port) else { return nil }
                return PeerAddress(host: host, port: portValue)
            }
        }
        return []
    }

    // MARK: UDP tracker

    private func udpAnnounce(_ url: URL) async -> [PeerAddress] {
        guard let host = url.host, let port = url.port, let portValue = UInt16(exactly: port) else { return [] }
        let socket = UDPSocket()
        defer { socket.close() }
        guard socket.open() else { return [] }

        // connect request: protocol id, action 0, random transaction id
        var connect = Data([0x00, 0x00, 0x04, 0x17, 0x27, 0x10, 0x19, 0x80])
        let connectTx = UInt32.random(in: 0...UInt32.max)
        connect.append(contentsOf: withUnsafeBytes(of: connectTx.bigEndian) { Array($0) })
        guard socket.send(connect, host: host, port: portValue),
              let connectReply = socket.receive(), connectReply.count >= 16 else { return [] }

        let connectionID = connectReply.subdata(in: 8..<16)

        var announce = Data()
        announce.append(contentsOf: withUnsafeBytes(of: UInt32(1).bigEndian) { Array($0) })
        let announceTx = UInt32.random(in: 0...UInt32.max)
        announce.append(contentsOf: withUnsafeBytes(of: announceTx.bigEndian) { Array($0) })
        announce.append(connectionID)
        announce.append(infoHash)
        announce.append(peerID)
        announce.append(contentsOf: withUnsafeBytes(of: UInt64(downloaded).bigEndian) { Array($0) })
        announce.append(contentsOf: withUnsafeBytes(of: UInt64(left).bigEndian) { Array($0) })
        announce.append(contentsOf: withUnsafeBytes(of: UInt64(uploaded).bigEndian) { Array($0) })
        announce.append(contentsOf: withUnsafeBytes(of: UInt32(0).bigEndian) { Array($0) })
        announce.append(contentsOf: withUnsafeBytes(of: UInt32(UInt32.max).bigEndian) { Array($0) })
        announce.append(contentsOf: withUnsafeBytes(of: port.bigEndian) { Array($0) })

        guard socket.send(announce, host: host, port: portValue),
              let reply = socket.receive(), reply.count > 20 else { return [] }

        return Self.parseCompact(reply.subdata(in: 20..<reply.count))
    }

    static func parseCompact(_ data: Data) -> [PeerAddress] {
        var peers: [PeerAddress] = []
        let bytes = [UInt8](data)
        var index = 0
        while index + 6 <= bytes.count {
            let host = "\(bytes[index]).\(bytes[index + 1]).\(bytes[index + 2]).\(bytes[index + 3])"
            let port = UInt16(bytes[index + 4]) << 8 | UInt16(bytes[index + 5])
            if port > 0 {
                peers.append(PeerAddress(host: host, port: port))
            }
            index += 6
        }
        return peers
    }
}

extension Data {
    /// Trackers expect the raw bytes percent-encoded, including non-printables.
    var percentEncoded: String {
        map { byte -> String in
            let isUnreserved = (byte >= 48 && byte <= 57)
                || (byte >= 65 && byte <= 90)
                || (byte >= 97 && byte <= 122)
            return isUnreserved ? String(UnicodeScalar(byte)) : String(format: "%%%02X", byte)
        }
        .joined()
    }
}

/// Small synchronous UDP wrapper over BSD sockets; the tracker exchange is
/// request/response, so blocking on a socket with a timeout is simpler than
/// pulling in Network.framework.
final class UDPSocket {
    private var handle: Int32 = -1

    func open() -> Bool {
        handle = socket(AF_INET, SOCK_DGRAM, 0)
        guard handle >= 0 else { return false }
        var timeout = timeval(tv_sec: 4, tv_usec: 0)
        setsockopt(handle, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        return true
    }

    func close() {
        if handle >= 0 {
            Darwin.close(handle)
            handle = -1
        }
    }

    func send(_ data: Data, host: String, port: UInt16) -> Bool {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return false }

        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                data.withUnsafeBytes { buffer in
                    sendto(
                        handle,
                        buffer.baseAddress,
                        data.count,
                        0,
                        sockaddrPointer,
                        socklen_t(MemoryLayout<sockaddr_in>.size)
                    )
                }
            }
        }
        return result == data.count
    }

    func receive() -> Data? {
        var buffer = [UInt8](repeating: 0, count: 2048)
        let read = recv(handle, &buffer, buffer.count, 0)
        guard read > 0 else { return nil }
        return Data(buffer.prefix(read))
    }
}
