import Foundation

/// BEP-9/BEP-10 peer wire: handshake, extension handshake, ut_metadata fetch,
/// and downloading the file's pieces in order so the local server can stream it.
final class PeerConnection {
    private let address: PeerAddress
    private let infoHash: Data
    private let peerID: Data
    private var handle: Int32 = -1
    private var buffer = Data()

    private(set) var supportsExtensions = false
    private(set) var metadataSize: Int?

    init(address: PeerAddress, infoHash: Data, peerID: Data) {
        self.address = address
        self.infoHash = infoHash
        self.peerID = peerID
    }

    deinit { close() }

    // MARK: Socket

    func connect(timeout: TimeInterval = 6) -> Bool {
        handle = socket(AF_INET, SOCK_STREAM, 0)
        guard handle >= 0 else { return false }

        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(handle, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(handle, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var one: Int32 = 1
        setsockopt(handle, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = address.port.bigEndian
        guard inet_pton(AF_INET, address.host, &addr.sin_addr) == 1 else { return false }

        let result = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(handle, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard result == 0 else { close(); return false }

        send(handshakeMessage())
        return true
    }

    func close() {
        if handle >= 0 {
            Darwin.close(handle)
            handle = -1
        }
        buffer.removeAll(keepingCapacity: false)
    }

    private func send(_ data: Data) {
        guard handle >= 0 else { return }
        let written = data.withUnsafeBytes { raw in
            Darwin.send(handle, raw.baseAddress, data.count, 0)
        }
        if written < 0 { broken = true }
    }

    /// Set once a socket write or read fails, so workers stop reusing it.
    private(set) var broken = false

    var isBroken: Bool { broken }

    private func readByte() -> UInt8? {
        var byte: UInt8 = 0
        let read = recv(handle, &byte, 1, MSG_WAITALL)
        guard read == 1 else {
            broken = true
            return nil
        }
        return byte
    }

    private func readExactly(_ count: Int) -> Data? {
        guard count > 0 else { return Data() }
        var data = Data(count: count)
        let read = data.withUnsafeMutableBytes { raw in
            recv(handle, raw.baseAddress, count, MSG_WAITALL)
        }
        guard read == count else {
            broken = true
            return nil
        }
        return data
    }

    // MARK: Handshake

    private func handshakeMessage() -> Data {
        var data = Data([19])
        data.append(contentsOf: Array("BitTorrent protocol".utf8))
        data.append(contentsOf: [0, 0, 0, 0, 0, 0x10, 0, 0]) // extension protocol bit
        data.append(infoHash)
        data.append(peerID)
        return data
    }

    /// Reads the 68-byte answer and records whether the peer speaks extensions.
    @discardableResult
    func readHandshake() -> Bool {
        guard let first = readByte(), first == 19,
              let protocolName = readExactly(19),
              String(data: protocolName, encoding: .utf8) == "BitTorrent protocol",
              let reserved = readExactly(8),
              let hash = readExactly(20),
              readExactly(20) != nil else { return false }
        guard hash == infoHash else { return false }

        supportsExtensions = reserved[5] & 0x10 != 0
        return true
    }

    /// Sends our extension handshake advertising ut_metadata, then waits for
    /// the peer's metadata size.
    func requestMetadataSize() -> Int? {
        guard supportsExtensions else { return nil }

        var handshake = Bencode.encode(.dict([
            "m": .dict([
                "ut_metadata": .int(1)
            ]),
            "v": .bytes(Data("RAIF PLUS 1.0".utf8))
        ]))
        send(extensionMessage(id: 0, payload: handshake))
        handshake.removeAll()

        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if let message = nextMessage(), message.type == 20 {
                if let size = parseMetadataSize(message.payload) {
                    metadataSize = size
                    return size
                }
            }
        }
        return nil
    }

    private func parseMetadataSize(_ payload: Data) -> Int? {
        // payload: byte 0 = extension id, then bencoded dict
        guard payload.count > 2 else { return nil }
        let body = payload.subdata(in: 1..<payload.count)
        guard let dict = Bencode.decode(body)?.dictValue else { return nil }
        return dict["metadata_size"]?.intValue
    }

    /// Requests the metadata in 16 KiB blocks and reassembles it.
    func fetchMetadata(size: Int) -> Data? {
        var pieces = Data(count: size)
        var offsets: [Int] = stride(from: 0, to: size, by: 16384).map { $0 }
        var attempts = 0
        let deadline = Date().addingTimeInterval(20)

        while !offsets.isEmpty, Date() < deadline, attempts < 40 {
            let offset = offsets.removeFirst()
            attempts += 1
            let request = Bencode.encode(.dict([
                "msg_type": .int(0),
                "piece": .int(offset / 16384)
            ]))
            send(extensionMessage(id: 1, payload: request))

            guard let message = nextExtensionMessage(), message.extensionID == 1 else { continue }
            let body = message.payload.subdata(in: 1..<message.payload.count)
            guard let dict = Bencode.decode(body)?.dictValue,
                  dict["msg_type"]?.intValue == 1,
                  let pieceIndex = dict["piece"]?.intValue else { continue }

            // find where the bencoding ends: the rest is raw bytes
            let rawStart = bencodeLength(dict) + 1
            guard rawStart < message.payload.count else { continue }
            let block = message.payload.subdata(in: rawStart..<message.payload.count)
            let start = pieceIndex * 16384
            let end = min(size, start + block.count)
            guard start < end else { continue }
            pieces.replaceSubrange(start..<end, with: block.prefix(end - start))
        }

        return offsets.isEmpty ? pieces : nil
    }

    private func bencodeLength(_ dict: [String: Bencode.Value]) -> Int {
        Bencode.encode(.dict(dict)).count
    }

    // MARK: Messages

    struct PeerMessage {
        let type: UInt8
        let payload: Data
    }

    func extensionMessage(id: UInt8, payload: Data) -> Data {
        var data = Data()
        let body = Data([id]) + payload
        var length = UInt32(body.count + 4).bigEndian
        data.append(contentsOf: withUnsafeBytes(of: &length) { Array($0) })
        data.append(20)
        data.append(body)
        return data
    }

    func nextMessage() -> PeerMessage? {
        guard let lengthPrefix = readExactly(4) else { return nil }
        let length = lengthPrefix.reduce(0) { $0 << 8 | Int($1) }
        guard length > 0, length < 2_000_000 else { return nil }
        guard let typeByte = readByte() else { return nil }
        var payload = Data()
        if length > 1 {
            guard let rest = readExactly(length - 1) else { return nil }
            payload = rest
        }
        return PeerMessage(type: typeByte, payload: payload)
    }

    func nextExtensionMessage() -> (extensionID: UInt8, payload: Data)? {
        var tries = 0
        while tries < 200 {
            tries += 1
            guard let message = nextMessage() else { return nil }
            if message.type == 20, !message.payload.isEmpty {
                let extID = message.payload[message.payload.startIndex]
                return (extID, message.payload)
            }
            if message.type == 0 { sendRequestAndInterested() }
        }
        return nil
    }

    func sendRequestAndInterested() {
        var interested = Data()
        var length = UInt32(1).bigEndian
        interested.append(contentsOf: withUnsafeBytes(of: &length) { Array($0) })
        interested.append(2)
        send(interested)
    }

    func sendRequest(piece: Int, offset: Int, length: Int) {
        var payload = Data()
        var index = UInt32(piece).bigEndian
        var begin = UInt32(offset).bigEndian
        var size = UInt32(length).bigEndian
        payload.append(contentsOf: withUnsafeBytes(of: &index) { Array($0) })
        payload.append(contentsOf: withUnsafeBytes(of: &begin) { Array($0) })
        payload.append(contentsOf: withUnsafeBytes(of: &size) { Array($0) })

        var message = Data()
        var total = UInt32(payload.count + 1).bigEndian
        message.append(contentsOf: withUnsafeBytes(of: &total) { Array($0) })
        message.append(6) // request
        message.append(payload)
        send(message)
    }

    // MARK: Peers

    /// Fetches the torrent metadata straight from peers via ut_metadata.
    func fetchInfoData() -> Data? {
        guard readHandshake() else { return nil }
        guard let size = requestMetadataSize(), size > 0, size < 8_000_000 else { return nil }
        return fetchMetadata(size: size)
    }
}
