import CryptoKit
import Foundation

/// Downloads pieces in playback order, verifying each SHA-1 before it is
/// exposed to the local server. A piece that fails verification goes back on
/// the queue for another peer.
actor PieceStore {
    nonisolated let info: TorrentInfo
    nonisolated let file: TorrentFileEntry

    private let handle: FileHandle
    private let url: URL
    private var available: Set<Int> = []
    private var inFlight: Set<Int> = []
    private var waiters: [Int: [CheckedContinuation<Void, Never>]] = [:]

    init(info: TorrentInfo, file: TorrentFileEntry, directory: URL) throws {
        self.info = info
        self.file = file
        let safeName = file.path.replacingOccurrences(of: "/", with: "_")
        let path = directory.appendingPathComponent("\(info.name)-\(safeName).part")
        if !FileManager.default.fileExists(atPath: path.path) {
            FileManager.default.createFile(atPath: path.path, contents: nil)
        }
        self.url = path
        self.handle = try FileHandle(forWritingTo: path)
        try handle.truncate(atOffset: UInt64(max(0, file.length)))
    }

    nonisolated var fileURL: URL { url }
    nonisolated var fileLength: Int64 { file.length }

    /// Pieces needed for this file, in the order they should arrive.
    nonisolated var pieceOrder: [Int] {
        guard file.length > 0 else { return [] }
        let first = Int(file.offset / Int64(info.pieceLength))
        let last = Int((file.offset + file.length - 1) / Int64(info.pieceLength))
        return Array(first...last)
    }

    // MARK: Queue

    /// Hands out the next piece nobody is downloading yet.
    func claimNext(from pending: inout [Int]) -> Int? {
        while !pending.isEmpty {
            let piece = pending.removeFirst()
            if available.contains(piece) { continue }
            if inFlight.contains(piece) { continue }
            inFlight.insert(piece)
            return piece
        }
        return nil
    }

    func release(_ piece: Int) {
        inFlight.remove(piece)
    }

    func isAvailable(_ piece: Int) -> Bool { available.contains(piece) }
    func inFlightCount() -> Int { inFlight.count }

    func markAvailable(_ piece: Int) {
        available.insert(piece)
        inFlight.remove(piece)
        waiters.removeValue(forKey: piece)?.forEach { $0.resume() }
    }

    func downloadedPieces() -> Int { available.count }

    // MARK: Disk

    /// Called by the HTTP server: returns once the pieces covering the range
    /// have been verified and written.
    func waitUntilReady(byteRange range: Range<Int64>, timeout: TimeInterval) async {
        let deadline = Date().addingTimeInterval(timeout)
        let first = Int(range.lowerBound / Int64(info.pieceLength))
        let last = Int(max(range.lowerBound, range.upperBound - 1) / Int64(info.pieceLength))
        for piece in first...max(first, last) {
            if available.contains(piece) { continue }
            if Date() > deadline { return }
            await withCheckedContinuation { continuation in
                if available.contains(piece) {
                    continuation.resume()
                } else {
                    waiters[piece, default: []].append(continuation)
                }
            }
        }
    }

    /// Verified bytes only; nil while a covering piece is still missing.
    func read(range: Range<Int64>) -> Data? {
        guard range.lowerBound >= 0, range.upperBound <= file.length else { return nil }
        let first = Int(range.lowerBound / Int64(info.pieceLength))
        let last = Int(max(range.lowerBound, range.upperBound - 1) / Int64(info.pieceLength))
        for piece in first...max(first, last) where !available.contains(piece) {
            return nil
        }
        do {
            try handle.seek(toOffset: UInt64(range.lowerBound))
            return try handle.read(upToCount: range.count)
        } catch {
            return nil
        }
    }

    /// Writes a verified piece, clipping it to this file's byte span.
    func write(piece: Int, data: Data) throws {
        let globalStart = Int64(piece) * Int64(info.pieceLength)
        let globalEnd = globalStart + Int64(data.count)
        let overlapStart = max(globalStart, file.offset)
        let overlapEnd = min(globalEnd, file.offset + file.length)
        guard overlapEnd > overlapStart else { return }

        let skip = Int(overlapStart - globalStart)
        let take = Int(overlapEnd - overlapStart)
        let slice = data.subdata(in: skip..<(skip + take))
        try handle.seek(toOffset: UInt64(overlapStart - file.offset))
        try handle.write(contentsOf: slice)
    }

    func close() {
        try? handle.close()
    }
}

/// Reads blocks from one peer with a small request pipeline, then writes the
/// verified piece into the shared store.
final class PieceWorker {
    private let info: TorrentInfo
    private let infoHash: Data
    private let peerID: Data
    private let store: PieceStore
    private var pending: [Int]
    private var peers: [PeerAddress]
    private let lock = NSLock()
    private var stopping = false

    private let blockSize = 16384
    private let pipeline = 8

    init(info: TorrentInfo, infoHash: Data, peerID: Data, store: PieceStore, peers: [PeerAddress], pending: [Int]) {
        self.info = info
        self.infoHash = infoHash
        self.peerID = peerID
        self.store = store
        self.peers = peers
        self.pending = pending
    }

    func stop() {
        lock.lock()
        stopping = true
        lock.unlock()
    }

    private var isStopping: Bool {
        lock.lock(); defer { lock.unlock() }
        return stopping
    }

    private func nextPeer() -> PeerAddress? {
        lock.lock(); defer { lock.unlock() }
        guard !peers.isEmpty else { return nil }
        return peers.removeFirst()
    }

    /// Runs until the shared queue is empty or no peers remain.
    func run() async {
        while !isStopping {
            guard let peer = nextPeer() else { break }

            let connection = PeerConnection(address: peer, infoHash: infoHash, peerID: peerID)
            guard connection.connect(), connection.readHandshake() else {
                connection.close()
                continue
            }

            while !isStopping {
                var local = pending
                guard let piece = await store.claimNext(from: &local) else {
                    pending = local
                    break
                }
                pending = local

                if let data = download(piece: piece, using: connection), verify(piece: piece, data: data) {
                    do {
                        try await store.write(piece: piece, data: data)
                        await store.markAvailable(piece)
                    } catch {
                        await store.release(piece)
                        pending.append(piece)
                    }
                } else {
                    await store.release(piece)
                    pending.append(piece)
                    if connection.isBroken { break }
                }
            }
            connection.close()
        }
    }

    // MARK: Piece

    private func download(piece: Int, using connection: PeerConnection) -> Data? {
        connection.sendRequestAndInterested()

        let length = info.pieceLength(at: piece)
        guard length > 0 else { return nil }

        var buffer = Data(count: length)
        var filled: Set<Int> = []
        var outstanding: Set<Int> = []
        var receivedBytes = 0
        var attempts = 0

        func requestMore() {
            var offset = 0
            while outstanding.count < pipeline, offset < length {
                let block = min(blockSize, length - offset)
                if !filled.contains(offset), !outstanding.contains(offset) {
                    connection.sendRequest(piece: piece, offset: offset, length: block)
                    outstanding.insert(offset)
                }
                offset += block
            }
        }

        requestMore()

        while receivedBytes < length, attempts < 900 {
            attempts += 1
            guard let message = connection.nextMessage() else { return nil }

            switch message.type {
            case 1: // unchoke
                requestMore()
            case 7: // piece
                guard message.payload.count >= 8 else { continue }
                let index = message.payload.prefix(4).reduce(0) { $0 << 8 | Int($1) }
                guard index == piece else { continue }
                let begin = message.payload.dropFirst(4).prefix(4).reduce(0) { $0 << 8 | Int($1) }
                let block = message.payload.dropFirst(8)
                guard begin >= 0, begin + block.count <= length, !block.isEmpty else { continue }

                buffer.replaceSubrange(begin..<(begin + block.count), with: block)
                if filled.insert(begin).inserted { receivedBytes += block.count }
                outstanding.remove(begin)
                requestMore()
            case 0: // choke
                return nil
            default:
                break
            }
        }

        return receivedBytes >= length ? buffer : nil
    }

    private func verify(piece: Int, data: Data) -> Bool {
        guard info.pieceHashes.indices.contains(piece) else { return false }
        return Data(Insecure.SHA1.hash(data: data)) == info.pieceHashes[piece]
    }
}
