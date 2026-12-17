import AVFoundation
import AVKit
import Observation
import SwiftUI

struct StreamSource: Identifiable, Hashable {
    let id: String
    let name: String
    let quality: String
    let ping: String
    let url: URL
    let healthy: Bool
    var note: String? = nil
    var torrentHash: String? = nil
    var trackers: [String] = []
    var fileIndex: Int? = nil

    var isTorrent: Bool { torrentHash != nil }
}

/// Owns the AVPlayer, the source failover policy and the track lists.
/// Every mutation happens on the main queue.
@Observable
final class PlayerModel {
    enum Phase: Equatable {
        case loading
        case playing
        case paused
        case switching(String)
        case failed(String)
    }

    var phase: Phase = .loading
    var time: Double = 0
    var duration: Double = 0
    var sourceIndex = 0
    var sources: [StreamSource]

    var audioOptions: [AVMediaSelectionOption] = []
    var subtitleOptions: [AVMediaSelectionOption] = []
    var selectedAudio: String?
    var selectedSubtitle: String?
    private var audioGroup: AVMediaSelectionGroup?
    private var subtitleGroup: AVMediaSelectionGroup?

    var countdown = 3
    var failReason = ""
    var nextSourceLabel = ""
    var playbackRate: Float = 1

    var cues: [SubtitleCue] = []
    var subtitleOffset: Double = 0
    var isLoadingSubtitles = false
    var subtitleStatus: String?

    var torrentStatus: String = ""
    var torrentProgress: Double = 0

    let player = AVPlayer()
    let torrent = TorrentEngine()

    private var timeObserver: Any?
    private var itemObservation: NSKeyValueObservation?
    private var failoverTask: Task<Void, Never>?
    private var pipController: AVPictureInPictureController?
    private weak var playerLayer: AVPlayerLayer?

    private let autoplay = UserDefaults.standard.object(forKey: "raif.autoplay") as? Bool ?? true

    var currentSource: StreamSource { sources[sourceIndex] }
    var isPlaying: Bool { player.rate > 0 }
    var progress: Double { duration > 0 ? min(1, max(0, time / duration)) : 0 }

    /// The cue that should be on screen right now, if any.
    var currentCue: String? {
        guard !cues.isEmpty else { return nil }
        let position = time + subtitleOffset
        return cues.first { position >= $0.start && position <= $0.end }?.text
    }

    init(sources: [StreamSource], startAt index: Int = 0, resumeAt position: Double = 0) {
        self.sources = sources.isEmpty ? SampleContent.streams : sources
        self.sourceIndex = min(max(0, index), self.sources.count - 1)
        self.pendingResume = position
        player.actionAtItemEnd = .pause
        addTimeObserver()
    }

    private var pendingResume: Double = 0

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        itemObservation?.invalidate()
        failoverTask?.cancel()
        torrent.stop()
    }

    // MARK: - Playback

    func start() {
        guard player.currentItem == nil else { return }
        let resume = pendingResume > 0 ? pendingResume : nil
        pendingResume = 0
        loadCurrent(resumeAt: resume)
    }

    func togglePlayback() {
        if case .failed = phase { return }
        if case .loading = phase { return }
        if player.rate > 0 {
            player.pause()
            phase = .paused
        } else {
            player.play()
            player.rate = playbackRate
            phase = .playing
        }
    }

    func seek(to seconds: Double) {
        let upper = duration > 0 ? duration : seconds
        let clamped = min(max(0, seconds), upper)
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600))
        time = clamped
    }

    func skip(_ delta: Double) {
        seek(to: time + delta)
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if player.rate > 0 {
            player.rate = rate
        }
    }

    private func loadCurrent(resumeAt: Double?) {
        failoverTask?.cancel()
        let source = sources[sourceIndex]
        phase = .loading
        failReason = ""

        if let hash = source.torrentHash {
            guard torrentEnabled else {
                fail(reason: "تشغيل التورنت معطّل من الإعدادات")
                return
            }
            loadTorrent(source: source, hash: hash, resumeAt: resumeAt)
            return
        }

        torrent.stop()
        play(url: source.url, resumeAt: resumeAt)
    }

    private func loadTorrent(source: StreamSource, hash: String, resumeAt: Double?) {
        torrentStatus = "جارٍ قراءة بيانات التورنت…"
        torrentProgress = 0
        torrent.stop()

        Task { @MainActor in
            do {
                let localURL = try await torrent.prepare(
                    infoHash: hash,
                    trackers: source.trackers,
                    fileIndex: source.fileIndex,
                    name: source.note
                )
                self.torrentStatus = "البث من التورنت"
                self.play(url: localURL, resumeAt: resumeAt)
            } catch {
                self.torrentStatus = error.localizedDescription
                self.fail(reason: error.localizedDescription)
            }
        }
    }

    private func play(url: URL, resumeAt: Double?) {
        let item = AVPlayerItem(url: url)
        item.preferredForwardBufferDuration = 6
        player.replaceCurrentItem(with: item)
        observe(item)
        if let resumeAt, resumeAt > 1 {
            player.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600))
        }
        if autoplay {
            player.play()
            player.rate = playbackRate
        }
    }

    private func observe(_ item: AVPlayerItem) {
        itemObservation?.invalidate()
        itemObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] item, _ in
            guard let self else { return }
            DispatchQueue.main.async {
                switch item.status {
                case .readyToPlay:
                    if case .failed = self.phase { return }
                    self.refreshTracks()
                    self.phase = self.player.rate > 0 ? .playing : .paused
                case .failed:
                    self.fail(reason: item.error?.localizedDescription ?? "تعذّر تشغيل المصدر")
                default:
                    break
                }
            }
        }
    }

    var aspect: AVLayerVideoGravity {
        switch UserDefaults.standard.string(forKey: "raif.aspect") ?? "fit" {
        case "fill": return .resizeAspectFill
        case "stretch": return .resize
        default: return .resizeAspect
        }
    }

    var hidesControls: Bool {
        UserDefaults.standard.object(forKey: "raif.hideControls") as? Bool ?? true
    }

    var autoFailoverEnabled: Bool {
        UserDefaults.standard.object(forKey: "raif.autoFailover") as? Bool ?? true
    }

    var torrentEnabled: Bool {
        UserDefaults.standard.object(forKey: "raif.torrentEnabled") as? Bool ?? true
    }

    private func addTimeObserver() {
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] current in
            guard let self else { return }
            let seconds = current.seconds
            if seconds.isFinite, seconds >= 0 {
                self.time = seconds
            }
            if let itemDuration = self.player.currentItem?.duration,
               itemDuration.isNumeric,
               itemDuration.seconds.isFinite,
               itemDuration.seconds > 0 {
                self.duration = itemDuration.seconds
            }
        }
    }

    // MARK: - Failover

    func fail(reason: String) {
        failoverTask?.cancel()
        player.pause()
        failReason = reason
        guard autoFailoverEnabled else {
            phase = .failed(reason)
            return
        }
        let next = nextHealthySource()
        nextSourceLabel = "\(sources[next].name) · \(sources[next].quality)"
        countdown = 3
        phase = .failed(reason)

        failoverTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for remaining in stride(from: 2, through: 0, by: -1) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { return }
                self.countdown = remaining
            }
            self.switchToNextSource()
        }
    }

    func switchToNextSource() {
        failoverTask?.cancel()
        guard sources.count > 1 else { return }
        let resume = time
        sourceIndex = nextHealthySource()
        phase = .switching(sources[sourceIndex].name)
        loadCurrent(resumeAt: resume)
    }

    func selectSource(_ index: Int) {
        guard sources.indices.contains(index), index != sourceIndex else { return }
        let resume = time
        sourceIndex = index
        phase = .switching(sources[index].name)
        loadCurrent(resumeAt: resume)
    }

    private func nextHealthySource() -> Int {
        for step in 1...sources.count {
            let candidate = (sourceIndex + step) % sources.count
            if sources[candidate].healthy { return candidate }
        }
        return sourceIndex
    }

    func dismissFailure() {
        failoverTask?.cancel()
        phase = .paused
    }

    // MARK: - Tracks

    func refreshTracks() {
        guard let item = player.currentItem else { return }

        if let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .audible) {
            audioGroup = group
            audioOptions = group.options
            selectedAudio = item.currentMediaSelection.selectedMediaOption(in: group)?.displayName
        } else {
            audioGroup = nil
            audioOptions = []
            selectedAudio = nil
        }

        if let group = item.asset.mediaSelectionGroup(forMediaCharacteristic: .legible) {
            subtitleGroup = group
            subtitleOptions = group.options
            selectedSubtitle = item.currentMediaSelection.selectedMediaOption(in: group)?.displayName
        } else {
            subtitleGroup = nil
            subtitleOptions = []
            selectedSubtitle = nil
        }
    }

    func selectAudio(_ option: AVMediaSelectionOption?) {
        guard let item = player.currentItem, let group = audioGroup else { return }
        item.select(option, in: group)
        selectedAudio = option?.displayName
    }

    func selectSubtitle(_ option: AVMediaSelectionOption?) {
        guard let item = player.currentItem, let group = subtitleGroup else { return }
        item.select(option, in: group)
        selectedSubtitle = option?.displayName
    }

    // MARK: - Subtitles

    func loadSubtitles(title: Title, addons: [InstalledAddon], language: String) async {
        guard language != "off" else {
            cues = []
            subtitleStatus = nil
            return
        }
        isLoadingSubtitles = true
        subtitleStatus = "جارٍ تحميل الترجمة…"
        let loaded = await SubtitleLoader().load(title: title, addons: addons, language: language)
        cues = loaded
        isLoadingSubtitles = false
        subtitleStatus = loaded.isEmpty ? "لا ترجمة متاحة لهذا العنوان" : "\(loaded.count) سطرًا"
    }

    func shiftSubtitles(by delta: Double) {
        subtitleOffset = min(10, max(-10, subtitleOffset + delta))
    }

    // MARK: - Picture in picture

    var isPipSupported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    func attach(layer: AVPlayerLayer) {
        playerLayer = layer
        if pipController == nil {
            let controller: AVPictureInPictureController? = AVPictureInPictureController(playerLayer: layer)
            controller?.canStartPictureInPictureAutomaticallyFromInline = true
            pipController = controller
        }
    }

    var isPipActive: Bool { pipController?.isPictureInPictureActive ?? false }

    func togglePip() {
        guard let pipController else { return }
        if pipController.isPictureInPictureActive {
            pipController.stopPictureInPicture()
        } else {
            pipController.startPictureInPicture()
        }
    }
}
