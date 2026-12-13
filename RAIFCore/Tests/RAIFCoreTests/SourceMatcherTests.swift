import XCTest
@testable import RAIFCore

final class SourceMatcherTests: XCTestCase {
    func testRequiredAudioLanguageFiltersMismatches() {
        let p = SourcePreferences(preferredAudioLanguage: "ar", audioPolicy: .required)
        let ar = StreamCandidate(id: "1", title: "Arabic", sourceName: "A", kind: .direct, audioLanguages: ["ar"])
        let en = StreamCandidate(id: "2", title: "English", sourceName: "B", kind: .direct, audioLanguages: ["en"])
        XCTAssertEqual(SourceMatcher.rank([en, ar], for: p).map(\.candidate.id), ["1"])
    }
    func testISO639ThreeLetterCodesMatchTwoLetterPreferences() {
        XCTAssertTrue(SourceMatcher.matchesLanguage("ar", in: ["ara"]))
        XCTAssertTrue(SourceMatcher.matchesLanguage("en-US", in: ["eng"]))
        XCTAssertTrue(SourceMatcher.matchesLanguage("zh", in: ["zho"]))
        XCTAssertFalse(SourceMatcher.matchesLanguage("ar", in: ["eng"]))
    }

    func testPreferredLanguageRanksButKeepsAlternatives() {
        let p = SourcePreferences(preferredAudioLanguage: "ar", audioPolicy: .preferred)
        let ar = StreamCandidate(id: "1", title: "Arabic", sourceName: "A", kind: .direct, audioLanguages: ["ar"])
        let en = StreamCandidate(id: "2", title: "English", sourceName: "B", kind: .direct, audioLanguages: ["en"])
        let result = SourceMatcher.rank([en, ar], for: p)
        XCTAssertEqual(result.count, 2); XCTAssertEqual(result.first?.candidate.id, "1")
    }
    func testUnavailableAndBelowMinimumQualityAreExcluded() {
        let p = SourcePreferences(minimumQuality: .p1080)
        let offline = StreamCandidate(id: "1", title: "Offline", sourceName: "A", kind: .direct, quality: .p2160, isAvailable: false)
        let low = StreamCandidate(id: "2", title: "Low", sourceName: "B", kind: .direct, quality: .p720)
        XCTAssertTrue(SourceMatcher.rank([offline, low], for: p).isEmpty)
    }
    func testHardSizeCapRejectsUnknownAndOversized() {
        let p = SourcePreferences(maximumFileSizeBytes: 2_000_000_000)
        let unknown = StreamCandidate(id: "1", title: "Unknown", sourceName: "A", kind: .torrent)
        let large = StreamCandidate(id: "2", title: "Large", sourceName: "B", kind: .torrent, fileSizeBytes: 3_000_000_000)
        XCTAssertTrue(SourceMatcher.rank([unknown, large], for: p).isEmpty)
    }
    func testPreferencesStoreSupportsDefaultsAndPerTitleOverride() throws {
        let suite = "raif-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SourcePreferencesStore(defaults: defaults, namespace: suite)
        let global = SourcePreferences(minimumQuality: .p720, preferredAudioLanguage: "ar")
        let local = SourcePreferences(minimumQuality: .p1080, preferredAudioLanguage: "en")
        try store.saveDefaults(global)
        try store.saveOverride(local, for: "tt123")
        XCTAssertEqual(store.preferences().minimumQuality, .p720)
        XCTAssertEqual(store.preferences(for: "tt123").minimumQuality, .p1080)
        store.removeOverride(for: "tt123")
        XCTAssertEqual(store.preferences(for: "tt123").minimumQuality, .p720)
    }

    func testMinimumSeedsIsEnforcedOnlyForTorrentSources() {
        let p = SourcePreferences(minimumSeeds: 10)
        let low = StreamCandidate(id: "1", title: "Low", sourceName: "A", kind: .torrent, seeds: 2)
        let good = StreamCandidate(id: "2", title: "Good", sourceName: "B", kind: .torrent, seeds: 20)
        let direct = StreamCandidate(id: "3", title: "Direct", sourceName: "C", kind: .direct)
        XCTAssertEqual(Set(SourceMatcher.rank([low, good, direct], for: p).map(\.candidate.id)), Set(["2", "3"]))
    }

    func testLowerLatencyImprovesFastestSourceRanking() {
        let p = SourcePreferences(preferFastest: true)
        let slow = StreamCandidate(id: "slow", title: "Slow", sourceName: "A", kind: .direct, latencyMilliseconds: 900)
        let fast = StreamCandidate(id: "fast", title: "Fast", sourceName: "B", kind: .direct, latencyMilliseconds: 50)
        XCTAssertEqual(SourceMatcher.rank([slow, fast], for: p).first?.candidate.id, "fast")
    }
}
