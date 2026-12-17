import Foundation

/// A tiny HTTP/1.1 server on localhost that serves the downloaded file with
/// Range support, so AVPlayer can stream it while the torrent is still filling.
final class LocalStreamServer {
    private var listener: Int32 = -1
    private var port: UInt16 = 0
    private let acceptQueue = DispatchQueue(label: "raif.stream.accept")
    private var store: PieceStore?
    private(set) var isRunning = false

    func start(store: PieceStore) throws -> URL {
        self.store = store
        if isRunning, port != 0, let url = URL(string: "http://127.0.0.1:\(port)/stream") {
            return url
        }

        listener = socket(AF_INET, SOCK_STREAM, 0)
        guard listener >= 0 else { throw StreamError.socket }
        var one: Int32 = 1
        setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &one, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bound = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, listen(listener, 8) == 0 else {
            close(listener)
            listener = -1
            throw StreamError.bind
        }

        var boundAddr = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &boundAddr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(listener, $0, &length)
            }
        }
        port = UInt16(bigEndian: boundAddr.sin_port)
        isRunning = true

        acceptQueue.async { [weak self] in self?.acceptLoop() }

        guard let url = URL(string: "http://127.0.0.1:\(port)/stream") else { throw StreamError.bind }
        return url
    }

    func stop() {
        isRunning = false
        if listener >= 0 {
            close(listener)
            listener = -1
        }
    }

    private func acceptLoop() {
        while isRunning {
            var clientAddr = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let client = withUnsafeMutablePointer(to: &clientAddr) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    accept(listener, $0, &length)
                }
            }
            guard client >= 0 else {
                if isRunning { usleep(20_000) }
                continue
            }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                Task { await self?.handle(client: client) }
            }
        }
    }

    private func handle(client: Int32) async {
        defer { close(client) }
        guard let store else { return }

        var tv = timeval(tv_sec: 10, tv_usec: 0)
        setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var one: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &one, socklen_t(MemoryLayout<Int32>.size))

        guard let request = readRequest(client) else { return }
        let length = store.fileLength
        guard length > 0 else {
            write(client, status: 503, body: Data(), extra: ["Content-Length": "0"])
            return
        }

        let range = Self.parseRange(request, length: length)
        let start = range?.lowerBound ?? 0
        let end = range?.upperBound ?? length

        if range == nil {
            // Player probing without a range still gets explicit support.
            writeHeaders(
                client,
                status: 200,
                extra: [
                    "Content-Length": "\(length)",
                    "Content-Type": "video/mp4",
                    "Accept-Ranges": "bytes"
                ]
            )
            return
        }

        writeHeaders(
            client,
            status: 206,
            extra: [
                "Content-Length": "\(end - start)",
                "Content-Range": "bytes \(start)-\(end - 1)/\(length)",
                "Content-Type": "video/mp4",
                "Accept-Ranges": "bytes"
            ]
        )

        var cursor = start
        let deadline = Date().addingTimeInterval(120)
        while cursor < end {
            let chunkEnd = min(cursor + 262_144, end)
            let range = cursor..<chunkEnd
            let dataTask = Task { await store.read(range: range) }
            var block = await dataTask.value
            if block == nil {
                await store.waitUntilReady(byteRange: range, timeout: 12)
                block = await store.read(range: range)
            }
            guard let block, !block.isEmpty else {
                if Date() > deadline { return }
                usleep(120_000)
                continue
            }
            let ok = block.withUnsafeBytes { raw in
                Darwin.send(client, raw.baseAddress, block.count, 0)
            }
            guard ok > 0 else { return }
            cursor += Int64(block.count)
        }
    }

    // MARK: HTTP

    private func readRequest(_ client: Int32) -> String? {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 1024)
        while data.count < 8192 {
            let read = recv(client, &buffer, buffer.count, 0)
            guard read > 0 else { return nil }
            data.append(contentsOf: buffer.prefix(read))
            if data.range(of: Data("\r\n\r\n".utf8)) != nil { break }
        }
        return String(data: data, encoding: .utf8)
    }

    static func parseRange(_ request: String, length: Int64) -> Range<Int64>? {
        guard let line = request.components(separatedBy: "\r\n").first(where: {
            $0.lowercased().hasPrefix("range:")
        }) else { return nil }

        guard let value = line.components(separatedBy: "=").last else { return nil }
        let parts = value.components(separatedBy: "-")
        guard parts.count >= 2 else { return nil }

        let startText = parts[0].trimmingCharacters(in: .whitespaces)
        let endText = parts[1].trimmingCharacters(in: .whitespaces)

        if startText.isEmpty, let suffix = Int64(endText) {
            let start = max(0, length - suffix)
            return start..<length
        }
        guard let start = Int64(startText) else { return nil }
        let end = endText.isEmpty ? length : min(Int64(endText) ?? length, length)
        guard start < end else { return nil }
        return start..<end
    }

    private func writeHeaders(_ client: Int32, status: Int, extra: [String: String]) {
        var head = "HTTP/1.1 \(status) \(status == 206 ? "Partial Content" : "OK")\r\n"
        head += "Connection: close\r\n"
        for (key, value) in extra.sorted(by: { $0.key < $1.key }) {
            head += "\(key): \(value)\r\n"
        }
        head += "\r\n"
        let data = Data(head.utf8)
        _ = data.withUnsafeBytes { Darwin.send(client, $0.baseAddress, data.count, 0) }
    }

    private func write(_ client: Int32, status: Int, body: Data, extra: [String: String]) {
        writeHeaders(client, status: status, extra: extra)
        if !body.isEmpty {
            _ = body.withUnsafeBytes { Darwin.send(client, $0.baseAddress, body.count, 0) }
        }
    }

    enum StreamError: Error {
        case socket
        case bind
    }
}
