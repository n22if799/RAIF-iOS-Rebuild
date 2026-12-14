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

    let player = AVPlayer()

    private var timeObserver: Any?
    private var itemObservation: NSKeyValueObservation?
    private var failoverTask: Task<Void, Never>?
    private var pipController: AVPictureInPictureController?
    private weak var playerLayer: AVPlayerLayer?

    var currentSource: StreamSource { sources[sourceIndex] }
    var isPlaying: Bool { player.rate > 0 }
    var progress: Double { duration > 0 ? min(1, max(0, time / duration)) : 0 }

    init(sources: [StreamSource]) {
        self.sources = sources
        player.actionAtItemEnd = .pause
        addTimeObserver()
    }

    deinit {
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        itemObservation?.invalidate()
        failoverTask?.cancel()
    }

    // MARK: - Playback

    func start() {
        guard player.currentItem == nil else { return }
        loadCurrent(resumeAt: nil)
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
        let item = AVPlayerItem(url: source.url)
        item.preferredForwardBufferDuration = 6
        player.replaceCurrentItem(with: item)
        observe(item)
        if let resumeAt, resumeAt > 1 {
            player.seek(to: CMTime(seconds: resumeAt, preferredTimescale: 600))
        }
        player.play()
        player.rate = playbackRate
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
