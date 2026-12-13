import Foundation
import XCTest
@testable import RAIFCore

private struct StubAddonFetcher: StremioAddonFetching {
    let manifest: StremioAddonManifest
    let streams: [StremioStreamDescriptor]

    func fetchManifest(at manifestURL: URL) async throws -> StremioAddonManifest { manifest }
    func fetchStreams(manifestURL: URL, type: String, id: String) async throws -> [StremioStreamDescriptor] { streams }
}

final class StremioSourceServiceTests: XCTestCase {
    func testDiscoversDirectAndMagnetSourcesAndRanksQuality() async throws {
        let manifestJSON = #"{"id":"org.test.addon","version":"1","name":"Test Addon","resources":["stream"]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(manifestJSON.utf8), requireStreams: true)
        let streamsJSON = #"{"streams":[{"name":"CDN","title":"1080p WEB-DL","url":"https://cdn.example/movie.m3u8","behaviorHints":{"proxyHeaders":{"request":{"Referer":"https://origin.example/","User-Agent":"RAIF-Test"}}}},{"name":"Torrent","title":"2160p 4K","url":"magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Torrent&tr=udp%3A%2F%2Ftracker.example%3A80"}]}"#
        let streams = try JSONDecoder().decode(StremioStreamsResponse.self, from: Data(streamsJSON.utf8)).streams
        let fetcher = StubAddonFetcher(manifest: manifest, streams: streams)

        let suite = "raif-source-service-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = SourcePreferencesStore(defaults: defaults, namespace: suite)
        let service = StremioSourceService(client: fetcher, preferencesStore: preferences)

        let result = await service.discover(
            type: "movie",
            id: "tt123",
            from: [StremioAddonInstall(manifestURL: URL(string: "https://addon.example/manifest.json")!)]
        )

        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(result.sources.count, 2)
        XCTAssertEqual(result.sources.first?.candidate.quality, .p2160)
        XCTAssertEqual(result.sources.first?.candidate.kind, .torrent)
        XCTAssertEqual(result.sources.last?.candidate.quality, .p1080)
        XCTAssertEqual(result.sources.last?.candidate.url?.absoluteString, "https://cdn.example/movie.m3u8")
        if case .some(.torrent(let hash, _, let displayName, let magnetURI)) = result.sources.first?.playbackTarget {
            XCTAssertEqual(hash, "0123456789012345678901234567890123456789")
            XCTAssertEqual(displayName, "2160p 4K")
            XCTAssertEqual(magnetURI, "magnet:?xt=urn:btih:0123456789012345678901234567890123456789&dn=Torrent&tr=udp%3A%2F%2Ftracker.example%3A80")
        } else {
            XCTFail("Expected a typed torrent hand-off target")
        }
        if case .some(.direct(let url, let headers)) = result.sources.last?.playbackTarget {
            XCTAssertEqual(url.absoluteString, "https://cdn.example/movie.m3u8")
            XCTAssertEqual(headers?["Referer"], "https://origin.example/")
            XCTAssertEqual(headers?["User-Agent"], "RAIF-Test")
        } else {
            XCTFail("Expected a typed direct playback target")
        }
    }

    func testQualityDetectionUsesWholeTokensInsteadOfTitleSubstrings() async throws {
        let manifestJSON = #"{"id":"org.test.addon","version":"1","name":"Test Addon","resources":["stream"]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(manifestJSON.utf8), requireStreams: true)
        let streams = [
            StremioStreamDescriptor(name: "Catalog", title: "Shahid Original", url: "https://cdn.example/a.mp4"),
            StremioStreamDescriptor(name: "HD", title: "WEB-DL 1080p", url: "https://cdn.example/b.mp4")
        ]
        let suite = "raif-quality-token-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StremioSourceService(
            client: StubAddonFetcher(manifest: manifest, streams: streams),
            preferencesStore: SourcePreferencesStore(defaults: defaults, namespace: suite)
        )
        let result = await service.discover(type: "movie", id: "tt123", from: [
            StremioAddonInstall(manifestURL: URL(string: "https://addon.example/manifest.json")!)
        ])
        let byTitle = Dictionary(uniqueKeysWithValues: result.sources.map { ($0.candidate.title, $0.candidate.quality) })
        XCTAssertEqual(byTitle["Shahid Original"], .unknown)
        XCTAssertEqual(byTitle["WEB-DL 1080p"], .p1080)
    }

    func testPreservesExplicitMetadataAndUsesUniqueIDsForDuplicateAddonInstalls() async throws {
        let manifestJSON = #"{"id":"org.test.addon","version":"1","name":"Test Addon","resources":["stream"]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(manifestJSON.utf8), requireStreams: true)
        let stream = StremioStreamDescriptor(
            name: "Direct",
            title: "1080p",
            url: "https://cdn.example/video.mp4",
            size: 1_500_000_000,
            seeders: 42,
            audioLanguages: ["ar"],
            subtitleLanguages: ["en"]
        )
        let suite = "raif-source-service-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StremioSourceService(
            client: StubAddonFetcher(manifest: manifest, streams: [stream]),
            preferencesStore: SourcePreferencesStore(defaults: defaults, namespace: suite)
        )
        let install = StremioAddonInstall(manifestURL: URL(string: "https://addon.example/manifest.json")!)
        let result = await service.discover(type: "movie", id: "tt123", from: [install, install])
        XCTAssertEqual(result.sources.count, 2)
        XCTAssertNotEqual(result.sources[0].id, result.sources[1].id)
        XCTAssertEqual(result.sources[0].candidate.fileSizeBytes, 1_500_000_000)
        XCTAssertEqual(result.sources[0].candidate.seeds, 42)
        XCTAssertEqual(result.sources[0].candidate.audioLanguages, ["ar"])
        XCTAssertEqual(result.sources[0].candidate.subtitleLanguages, ["en"])
    }

    func testDiscoversSubtitleTracksAndRejectsUnsafeSubtitleURLs() async throws {
        struct SubtitleFetcher: StremioAddonFetching {
            let manifest: StremioAddonManifest
            func fetchManifest(at url: URL) async throws -> StremioAddonManifest { manifest }
            func fetchStreams(manifestURL: URL, type: String, id: String) async throws -> [StremioStreamDescriptor] { [] }
            func fetchSubtitles(manifestURL: URL, type: String, id: String) async throws -> [StremioSubtitleDescriptor] {
                [
                    StremioSubtitleDescriptor(id: "en-1", url: "https://subs.example/en.vtt", lang: "eng"),
                    StremioSubtitleDescriptor(id: "ar-1", url: "https://subs.example/ar.vtt", lang: "ara"),
                    StremioSubtitleDescriptor(id: "bad", url: "https://user:pass@subs.example/bad.vtt", lang: "eng")
                ]
            }
        }
        let json = #"{"id":"org.subs.addon","version":"1","name":"Subs","resources":["subtitles"]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(json.utf8))
        let suite = "raif-subtitle-service-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferencesStore = SourcePreferencesStore(defaults: defaults, namespace: suite)
        try preferencesStore.saveDefaults(SourcePreferences(preferredSubtitleLanguage: "ar"))
        let service = StremioSourceService(client: SubtitleFetcher(manifest: manifest),
                                           preferencesStore: preferencesStore)
        let result = await service.discoverSubtitles(type: "movie", id: "tt123", from: [
            StremioAddonInstall(manifestURL: URL(string: "https://addon.example/manifest.json")!)
        ])
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertEqual(result.subtitles.count, 2)
        XCTAssertEqual(result.subtitles.first?.subtitle.lang, "ara")
        XCTAssertEqual(result.subtitles.first?.subtitle.id, "ar-1")
        XCTAssertEqual(result.subtitles.first?.subtitle.downloadURL?.absoluteString, "https://subs.example/ar.vtt")
    }

    func testReportsAddonFailuresWithoutDiscardingSuccessfulSources() async throws {
        struct PartialFetcher: StremioAddonFetching {
            let manifest: StremioAddonManifest
            func fetchManifest(at url: URL) async throws -> StremioAddonManifest {
                if url.host == "bad.example" { throw AddonRequestError.httpStatus(503) }
                return manifest
            }
            func fetchStreams(manifestURL: URL, type: String, id: String) async throws -> [StremioStreamDescriptor] {
                [StremioStreamDescriptor(name: "Direct", title: "720p", url: "https://cdn.example/video.mp4")]
            }
        }
        let json = #"{"id":"org.test.addon","version":"1","name":"Test Addon","resources":["stream"]}"#
        let manifest = try StremioAddonValidator.decodeManifest(Data(json.utf8), requireStreams: true)
        let suite = "raif-source-service-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StremioSourceService(client: PartialFetcher(manifest: manifest),
                                           preferencesStore: SourcePreferencesStore(defaults: defaults, namespace: suite))
        let result = await service.discover(type: "movie", id: "tt123", from: [
            StremioAddonInstall(manifestURL: URL(string: "https://bad.example/manifest.json")!),
            StremioAddonInstall(manifestURL: URL(string: "https://good.example/manifest.json")!)
        ])
        XCTAssertEqual(result.failures.count, 1)
        XCTAssertEqual(result.sources.count, 1)
    }
    func testFallsBackToValidInfoHashWhenURLIsUnsupported() throws {
        let stream = StremioStreamDescriptor(
            name: "Torrent fallback",
            title: "1080p",
            url: "rtmp://unsupported.example/live",
            infoHash: "0123456789012345678901234567890123456789"
        )
        guard case .some(.magnet(let hash, _)) = stream.playableLink else {
            return XCTFail("A valid infoHash should remain playable when the URL scheme is unsupported")
        }
        XCTAssertEqual(hash, "0123456789012345678901234567890123456789")
    }

}
