import Foundation
import Observation

/// Orchestrates a torrent stream: resolve metadata (from a magnet or a .torrent
/// URL), find peers, download the requested file's pieces in order, and serve
/// them over localhost so AVPlayer can play while it fills.
@Observable
final class TorrentEngine {
    enum Phase: Equatable {
        case idle
        case resolvingMetadata
        case findingPeers
        case buffering
        case ready
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var progress: Double = 0
    private(set) var peersFound = 0
    private(set) var statusLine = ""

    private var store: PieceStore?
    private var server: LocalStreamServer?
    private var workers: [Task<Void, Never>] = []
    private var localURL: URL?

    private let peerID: Data = {
        var bytes = Data("RAIFPLUS".utf8)
        bytes.append(contentsOf: (0..<12).map { _ in UInt8.random(in: 33...126) })
        return bytes
    }()

    private let cacheDirectory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("TorrentStreams", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    // MARK: Public

    /// Returns a localhost URL that plays while the torrent downloads.
    func prepare(infoHash: String, trackers: [String], fileIndex: Int?, name: String?) async throws -> URL {
        guard let hash = Data(hexString: infoHash), hash.count == 20 else {
            throw EngineError.badInfoHash
        }

        phase = .resolvingMetadata
        statusLine = "جارٍ قراءة بيانات التورنت…"

        let infoData = try await resolveInfoData(hash: hash, trackers: trackers, name: name)
        guard let info = TorrentInfo(infoData: infoData) else {
            throw EngineError.badMetadata
        }

        phase = .findingPeers
        statusLine = "جارٍ البحث عن أقران…"

        let client = TrackerClient(infoHash: hash, peerID: peerID, port: 6881)
        var peers = await client.peers(from: trackers)
        if peers.isEmpty {
            peers = await client.peers(from: Self.defaultTrackers)
        }
        peersFound = peers.count
        guard !peers.isEmpty else {
            phase = .failed("لا يوجد أقران لهذا التورنت")
            throw EngineError.noPeers
        }

        let file = info.file(at: fileIndex)
        let store = try PieceStore(info: info, file: file, directory: cacheDirectory)
        self.store = store

        let server = LocalStreamServer()
        let url = try server.start(store: store)
        self.server = server
        self.localURL = url

        phase = .buffering
        statusLine = "جارٍ تجهيز البث…"

        // Split the peer list across a few workers so pieces arrive in parallel
        // while still being requested in playback order.
        let queue = store.pieceOrder
        let workerCount = min(4, max(1, peers.count / 3))
        let perWorker = max(1, queue.count / workerCount)
        var cursor = 0

        for _ in 0..<workerCount {
            let slice = Array(queue[cursor..<min(cursor + perWorker, queue.count)])
            cursor += perWorker
            guard !slice.isEmpty else { continue }
            let worker = PieceWorker(
                info: info,
                infoHash: hash,
                peerID: peerID,
                store: store,
                peers: peers,
                pending: slice
            )
            let task = Task.detached(priority: .userInitiated) {
                await worker.run()
            }
            workers.append(task)
        }

        // Wait until the opening pieces are on disk so playback starts fast.
        let firstRange = 0..<min(file.length, Int64(info.pieceLength) * 2)
        await store.waitUntilReady(byteRange: firstRange, timeout: 25)

        let firstPiece = Int(file.offset / Int64(info.pieceLength))
        let ready = await store.isAvailable(firstPiece)
        phase = ready ? .ready : .buffering
        statusLine = ready ? "البث جاهز" : "ما زال يجمع القطع…"

        startProgressLoop()
        return url
    }

    func stop() {
        workers.forEach { $0.cancel() }
        workers.removeAll()
        server?.stop()
        server = nil
        Task { await store?.close() }
        store = nil
        phase = .idle
        progress = 0
    }

    // MARK: Metadata

    private func resolveInfoData(hash: Data, trackers: [String], name: String?) async throws -> Data {
        // Try peers directly: many magnets have no web seed and this is the
        // only path that works for a pure info hash.
        let client = TrackerClient(infoHash: hash, peerID: peerID, port: 6881)
        var peers = await client.peers(from: trackers.isEmpty ? Self.defaultTrackers : trackers)
        if peers.isEmpty {
            peers = await client.peers(from: Self.defaultTrackers)
        }
        peersFound = peers.count

        for peer in peers.prefix(12) {
            let connection = PeerConnection(address: peer, infoHash: hash, peerID: peerID)
            if let data = connection.fetchInfoData() {
                connection.close()
                return data
            }
            connection.close()
        }
        throw EngineError.noMetadata
    }

    private func startProgressLoop() {
        Task { [weak self] in
            while let self, self.phase != .idle {
                try? await Task.sleep(nanoseconds: 900_000_000)
                guard let store = self.store else { return }
                let order = await store.pieceOrder
                let done = await store.downloadedPieces()
                let total = max(1, order.count)
                self.progress = min(1, Double(done) / Double(total))
                if self.progress >= 0.999 {
                    self.phase = .ready
                    self.statusLine = "اكتمل التنزيل"
                }
            }
        }
    }

    enum EngineError: LocalizedError {
        case badInfoHash
        case badMetadata
        case noPeers
        case noMetadata

        var errorDescription: String? {
            switch self {
            case .badInfoHash: return "بصمة التورنت غير صالحة"
            case .badMetadata: return "ملف التورنت تالف"
            case .noPeers: return "لا يوجد أقران متاحون الآن"
            case .noMetadata: return "تعذّر جلب بيانات التورنت من الأقران"
            }
        }
    }

    /// Public trackers used when the add-on supplies no announce list.
    static let defaultTrackers: [String] = [
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://open.demonii.com:1337/announce",
        "udp://tracker.openbittorrent.com:6969/announce",
        "udp://exodus.desync.com:6969/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://open.stealth.si:80/announce",
        "udp://tracker.moeking.me:6969/announce",
        "udp://tracker.dler.org:6969/announce",
        "https://tracker.tamersunion.org:443/announce",
        "https://tracker.gbitt.info:443/announce"
    ]
}
