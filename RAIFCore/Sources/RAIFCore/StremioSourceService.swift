import Foundation

public struct StremioAddonInstall: Equatable, Sendable {
    public let manifestURL: URL
    public init(manifestURL: URL) { self.manifestURL = manifestURL }
}

public enum StremioPlaybackTarget: Equatable, Sendable {
    case direct(URL, headers: [String: String]?)
    case torrent(infoHash: String, fileIndex: Int?, displayName: String?, magnetURI: String?)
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
            let originalMagnet = stream.url.flatMap { value -> String? in
                guard URLComponents(string: value)?.scheme?.lowercased() == "magnet" else { return nil }
                return value
            }
            let magnetURI = originalMagnet ?? "magnet:?xt=urn:btih:\(infoHash)"
            return .torrent(infoHash: infoHash,
                            fileIndex: stream.fileIdx.flatMap { $0 >= 0 ? $0 : nil },
                            displayName: displayName,
                            magnetURI: magnetURI)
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
                                   from addons: [StremioAddonInstall],
                                   contentID: String? = nil) async -> StremioSubtitleDiscoveryResult {
        let preferredLanguage = preferencesStore.preferences(for: contentID).preferredSubtitleLanguage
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
        if let preferredLanguage {
            subtitles = subtitles.enumerated().sorted { lhs, rhs in
                let lhsMatches = SourceMatcher.matchesLanguage(preferredLanguage, in: [lhs.element.subtitle.lang])
                let rhsMatches = SourceMatcher.matchesLanguage(preferredLanguage, in: [rhs.element.subtitle.lang])
                if lhsMatches != rhsMatches { return lhsMatches }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }
        return StremioSubtitleDiscoveryResult(subtitles: subtitles, failures: failures)
    }

    private static func quality(in text: String) -> VideoQuality {
        // Match complete quality tokens; substring checks misclassify titles such as "Shahid".
        func containsToken(_ pattern: String) -> Bool {
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        if containsToken(#"(?<![a-z0-9])(?:2160p|4k|uhd)(?![a-z0-9])"#) { return .p2160 }
        if containsToken(#"(?<![a-z0-9])(?:1440p|2k)(?![a-z0-9])"#) { return .p1440 }
        if containsToken(#"(?<![a-z0-9])(?:1080p|fhd)(?![a-z0-9])"#) { return .p1080 }
        if containsToken(#"(?<![a-z0-9])(?:720p|hd)(?![a-z0-9])"#) { return .p720 }
        if containsToken(#"(?<![a-z0-9])480p(?![a-z0-9])"#) { return .p480 }
        return .unknown
    }
}
