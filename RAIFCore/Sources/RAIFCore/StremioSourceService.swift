import Foundation

public struct StremioAddonInstall: Equatable, Sendable {
    public let manifestURL: URL
    public init(manifestURL: URL) { self.manifestURL = manifestURL }
}

public enum StremioPlaybackTarget: Equatable, Sendable {
    case direct(URL, headers: [String: String]?)
    case torrent(infoHash: String, fileIndex: Int?, displayName: String?)
}

public struct RankedStremioSource: Equatable, Sendable, Identifiable {
    public let id: String
    public let addon: StremioAddonManifest
    public let stream: StremioStreamDescriptor
    public let ranking: RankedSource
    public var candidate: StreamCandidate { ranking.candidate }

    /// Explicit hand-off contract for the host app's direct player or torrent engine.
    public var playbackTarget: StremioPlaybackTarget? {
        switch stream.playableLink {
        case .some(.direct(let url)):
            return .direct(url, headers: stream.behaviorHints?.proxyHeaders?.request)
        case .some(.magnet(let infoHash, let displayName)):
            return .torrent(infoHash: infoHash, fileIndex: stream.fileIdx, displayName: displayName)
        case .some(.unsupported), .none:
            return nil
        }
    }
}

public struct StremioAddonFailure: Equatable, Sendable {
    public let manifestURL: URL
    public let message: String
}

public struct StremioSourceDiscoveryResult: Equatable, Sendable {
    public let sources: [RankedStremioSource]
    public let failures: [StremioAddonFailure]
    public var isEmpty: Bool { sources.isEmpty }
}

public struct StremioSubtitleSource: Equatable, Sendable, Identifiable {
    public let id: String
    public let addon: StremioAddonManifest
    public let subtitle: StremioSubtitleDescriptor
}

public struct StremioSubtitleDiscoveryResult: Equatable, Sendable {
    public let subtitles: [StremioSubtitleSource]
    public let failures: [StremioAddonFailure]
}

/// Coordinates manifest validation, stream retrieval, playable-link parsing and
/// preference-based ranking. The app's player must still consume the selected link.
public final class StremioSourceService: @unchecked Sendable {
    private let client: any StremioAddonFetching
    private let preferencesStore: SourcePreferencesStore

    public init(client: any StremioAddonFetching = StremioAddonClient(),
                preferencesStore: SourcePreferencesStore = SourcePreferencesStore()) {
        self.client = client
        self.preferencesStore = preferencesStore
    }

    public func discover(type: String, id: String, from addons: [StremioAddonInstall],
                         contentID: String? = nil) async -> StremioSourceDiscoveryResult {
        let preferences = preferencesStore.preferences(for: contentID)
        var candidates: [(addon: StremioAddonManifest, stream: StremioStreamDescriptor, candidate: StreamCandidate)] = []
        var failures: [StremioAddonFailure] = []

        // Sequential requests keep the number of simultaneous third-party requests bounded.
        for (addonIndex, install) in addons.enumerated() {
            if Task.isCancelled { break }
            do {
                let manifest = try await client.fetchManifest(at: install.manifestURL)
                guard manifest.canHandleStream(type: type, id: id) else { continue }
                let streams = try await client.fetchStreams(manifestURL: install.manifestURL, type: type, id: id)
                for (index, stream) in streams.enumerated() {
                    guard let link = stream.playableLink else { continue }
                    let kind: SourceKind
                    let playableURL: URL?
                    switch link {
                    case .direct(let url):
                        kind = .direct
                        playableURL = url
                    case .magnet:
                        kind = .torrent
                        playableURL = nil
                    case .unsupported:
                        continue
                    }
                    let title = stream.title ?? stream.name ?? manifest.name
                    let candidate = StreamCandidate(
                        id: "\(addonIndex):\(manifest.id):\(index)",
                        title: title,
                        sourceName: stream.name ?? manifest.name,
                        url: playableURL,
                        kind: kind,
                        quality: Self.quality(in: [title, stream.description, stream.behaviorHints?.filename].compactMap { $0 }.joined(separator: " ")),
                        audioLanguages: stream.audioLanguages ?? [],
                        subtitleLanguages: stream.subtitleLanguages ?? [],
                        fileSizeBytes: stream.size ?? stream.behaviorHints?.videoSize,
                        seeds: stream.seeders
                    )
                    candidates.append((manifest, stream, candidate))
                }
            } catch is CancellationError {
                break
            } catch {
                if Task.isCancelled { break }
                failures.append(StremioAddonFailure(manifestURL: install.manifestURL,
                                                    message: String(describing: error)))
            }
        }

        let ranked = SourceMatcher.rank(candidates.map(\.candidate), for: preferences)
        let byID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.candidate.id, $0) })
        let results = ranked.compactMap { item -> RankedStremioSource? in
            guard let source = byID[item.candidate.id] else { return nil }
            return RankedStremioSource(id: item.candidate.id, addon: source.addon,
                                       stream: source.stream, ranking: item)
        }
        return StremioSourceDiscoveryResult(sources: results, failures: failures)
    }

    public func discoverSubtitles(type: String, id: String,
                                   from addons: [StremioAddonInstall]) async -> StremioSubtitleDiscoveryResult {
        var subtitles: [StremioSubtitleSource] = []
        var failures: [StremioAddonFailure] = []

        for (addonIndex, install) in addons.enumerated() {
            if Task.isCancelled { break }
            do {
                let manifest = try await client.fetchManifest(at: install.manifestURL)
                guard manifest.canHandle(resource: "subtitles", type: type, id: id) else { continue }
                let values = try await client.fetchSubtitles(manifestURL: install.manifestURL, type: type, id: id)
                for (index, subtitle) in values.enumerated() where subtitle.downloadURL != nil {
                    subtitles.append(StremioSubtitleSource(
                        id: "\(addonIndex):\(manifest.id):\(subtitle.id):\(index)",
                        addon: manifest,
                        subtitle: subtitle
                    ))
                }
            } catch is CancellationError {
                break
            } catch {
                if Task.isCancelled { break }
                failures.append(StremioAddonFailure(manifestURL: install.manifestURL,
                                                    message: String(describing: error)))
            }
        }
        return StremioSubtitleDiscoveryResult(subtitles: subtitles, failures: failures)
    }

    private static func quality(in text: String) -> VideoQuality {
        let normalized = text.lowercased()
        if normalized.contains("2160p") || normalized.contains("4k") || normalized.contains("uhd") { return .p2160 }
        if normalized.contains("1440p") || normalized.contains("2k") { return .p1440 }
        if normalized.contains("1080p") || normalized.contains("fhd") { return .p1080 }
        if normalized.contains("720p") || normalized.contains("hd") { return .p720 }
        if normalized.contains("480p") { return .p480 }
        return .unknown
    }
}
