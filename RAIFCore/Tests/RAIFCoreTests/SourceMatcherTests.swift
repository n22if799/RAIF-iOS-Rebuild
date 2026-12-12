import XCTest
@testable import RAIFCore

final class SourceMatcherTests: XCTestCase {
    func testRequiredAudioLanguageFiltersMismatches() {
        let p = SourcePreferences(preferredAudioLanguage: "ar", audioPolicy: .required)
        let ar = StreamCandidate(id: "1", title: "Arabic", sourceName: "A", kind: .direct, audioLanguages: ["ar"])
        let en = StreamCandidate(id: "2", title: "English", sourceName: "B", kind: .direct, audioLanguages: ["en"])
        XCTAssertEqual(SourceMatcher.rank([en, ar], for: p).map(\.candidate.id), ["1"])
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
    func testPreferencesStoreSupportsDefaultsAndPerTitleOverride() throws {\n        let suite = "raif-tests-" + UUID().uuidString\n        let defaults = UserDefaults(suiteName: suite)!\n        defer { defaults.removePersistentDomain(forName: suite) }\n        let store = SourcePreferencesStore(defaults: defaults, namespace: suite)\n        let global = SourcePreferences(minimumQuality: .p720, preferredAudioLanguage: "ar")\n        let local = SourcePreferences(minimumQuality: .p1080, preferredAudioLanguage: "en")\n        try store.saveDefaults(global)\n        try store.saveOverride(local, for: "tt123")\n        XCTAssertEqual(store.preferences().minimumQuality, .p720)\n        XCTAssertEqual(store.preferences(for: "tt123").minimumQuality, .p1080)\n        store.removeOverride(for: "tt123")\n        XCTAssertEqual(store.preferences(for: "tt123").minimumQuality, .p720)\n    }\n\n    func testMinimumSeedsIsEnforced() {
        let p = SourcePreferences(minimumSeeds: 10)
        let low = StreamCandidate(id: "1", title: "Low", sourceName: "A", kind: .torrent, seeds: 2)
        let good = StreamCandidate(id: "2", title: "Good", sourceName: "B", kind: .torrent, seeds: 20)
        XCTAssertEqual(SourceMatcher.rank([low, good], for: p).map(\.candidate.id), ["2"])
    }
}
