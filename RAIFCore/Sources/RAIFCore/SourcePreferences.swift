import Foundation

public enum VideoQuality: Int, Codable, CaseIterable, Comparable, Sendable {
    case unknown = 0, p480 = 480, p720 = 720, p1080 = 1080, p1440 = 1440, p2160 = 2160
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}
public enum SourceKind: String, Codable, CaseIterable, Sendable { case direct, torrent, unknown }
public enum TrackPolicy: String, Codable, Sendable { case any, preferred, required }

public struct SourcePreferences: Codable, Equatable, Sendable {
    public var minimumQuality: VideoQuality
    public var maximumQuality: VideoQuality
    public var preferredAudioLanguage: String?
    public var audioPolicy: TrackPolicy
    public var preferredSubtitleLanguage: String?
    public var subtitlePolicy: TrackPolicy
    public var allowedKinds: Set<SourceKind>
    public var maximumFileSizeBytes: Int64?
    public var minimumSeeds: Int?
    public var preferFastest: Bool
    public var allowUnknownMetadata: Bool

    public init(minimumQuality: VideoQuality = .unknown, maximumQuality: VideoQuality = .p2160,
                preferredAudioLanguage: String? = nil, audioPolicy: TrackPolicy = .preferred,
                preferredSubtitleLanguage: String? = nil, subtitlePolicy: TrackPolicy = .preferred,
                allowedKinds: Set<SourceKind> = [.direct, .torrent], maximumFileSizeBytes: Int64? = nil,
                minimumSeeds: Int? = nil, preferFastest: Bool = true, allowUnknownMetadata: Bool = true) {
        self.minimumQuality = minimumQuality
        self.maximumQuality = max(minimumQuality, maximumQuality)
        self.preferredAudioLanguage = Self.normalized(preferredAudioLanguage)
        self.audioPolicy = audioPolicy
        self.preferredSubtitleLanguage = Self.normalized(preferredSubtitleLanguage)
        self.subtitlePolicy = subtitlePolicy
        self.allowedKinds = allowedKinds
        self.maximumFileSizeBytes = maximumFileSizeBytes
        self.minimumSeeds = minimumSeeds
        self.preferFastest = preferFastest
        self.allowUnknownMetadata = allowUnknownMetadata
    }
    static func normalized(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !value.isEmpty else { return nil }
        return value
    }
}

public struct StreamCandidate: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var sourceName: String
    public var url: URL?
    public var kind: SourceKind
    public var quality: VideoQuality
    public var audioLanguages: [String]
    public var subtitleLanguages: [String]
    public var fileSizeBytes: Int64?
    public var seeds: Int?
    public var speedBitsPerSecond: Int?
    public var isAvailable: Bool
    public var latencyMilliseconds: Int?

    public init(id: String, title: String, sourceName: String, url: URL? = nil, kind: SourceKind,
                quality: VideoQuality = .unknown, audioLanguages: [String] = [], subtitleLanguages: [String] = [],
                fileSizeBytes: Int64? = nil, seeds: Int? = nil, speedBitsPerSecond: Int? = nil,
                isAvailable: Bool = true, latencyMilliseconds: Int? = nil) {
        self.id = id; self.title = title; self.sourceName = sourceName; self.url = url
        self.kind = kind; self.quality = quality; self.audioLanguages = audioLanguages
        self.subtitleLanguages = subtitleLanguages; self.fileSizeBytes = fileSizeBytes
        self.seeds = seeds; self.speedBitsPerSecond = speedBitsPerSecond
        self.isAvailable = isAvailable; self.latencyMilliseconds = latencyMilliseconds
    }
}
public struct RankedSource: Equatable, Sendable {
    public let candidate: StreamCandidate
    public let score: Int
    public let reasons: [String]
}

public enum SourceMatcher {
    public static func rank(_ candidates: [StreamCandidate], for preferences: SourcePreferences) -> [RankedSource] {
        candidates.compactMap { candidate in
            guard candidate.isAvailable, preferences.allowedKinds.contains(candidate.kind) else { return nil }
            if candidate.quality == .unknown {
                guard preferences.allowUnknownMetadata else { return nil }
            } else if candidate.quality < preferences.minimumQuality || candidate.quality > preferences.maximumQuality { return nil }
            if let cap = preferences.maximumFileSizeBytes {
                guard let size = candidate.fileSizeBytes, size <= cap else { return nil }
            }
            if let minimum = preferences.minimumSeeds, candidate.kind == .torrent {
                guard let seeds = candidate.seeds, seeds >= minimum else { return nil }
            }
            if preferences.audioPolicy == .required, let language = preferences.preferredAudioLanguage,
               !contains(language, in: candidate.audioLanguages) { return nil }
            if preferences.subtitlePolicy == .required, let language = preferences.preferredSubtitleLanguage,
               !contains(language, in: candidate.subtitleLanguages) { return nil }

            var score = 0
            var reasons: [String] = []
            if candidate.quality != .unknown { score += candidate.quality.rawValue / 100; reasons.append("الجودة: \(candidate.quality.rawValue)p") }
            else { reasons.append("الجودة غير معروفة") }
            if let language = preferences.preferredAudioLanguage, contains(language, in: candidate.audioLanguages) {
                score += 35; reasons.append("الصوت يطابق اللغة المفضلة")
            }
            if let language = preferences.preferredSubtitleLanguage, contains(language, in: candidate.subtitleLanguages) {
                score += 25; reasons.append("الترجمة تطابق اللغة المفضلة")
            }
            if let speed = candidate.speedBitsPerSecond, speed > 0 {
                if preferences.preferFastest { score += min(40, speed / 1_000_000) }
                reasons.append("السرعة مقاسة")
            } else { reasons.append("السرعة لم تُقَس بعد") }
            if let latency = candidate.latencyMilliseconds, latency >= 0 {
                if preferences.preferFastest { score += max(0, 30 - latency / 50) }
                reasons.append("زمن الاستجابة: \\(latency)ms")
            }
            if let seeds = candidate.seeds, candidate.kind == .torrent {
                score += min(20, seeds / 10); reasons.append("عدد الموزعين: \(seeds)")
            }
            if candidate.kind == .direct { score += 5 }
            return RankedSource(candidate: candidate, score: score, reasons: reasons)
        }.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.candidate.title.localizedCaseInsensitiveCompare($1.candidate.title) == .orderedAscending
        }
    }
    public static func matchesLanguage(_ language: String, in values: [String]) -> Bool {
        contains(language, in: values)
    }

    private static func contains(_ language: String, in values: [String]) -> Bool {
        func canonical(_ raw: String) -> String {
            let primary = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased().replacingOccurrences(of: "_", with: "-")
                .split(separator: "-").first.map(String.init) ?? ""
            let aliases = [
                "ara": "ar", "eng": "en", "fra": "fr", "fre": "fr",
                "deu": "de", "ger": "de", "spa": "es", "ita": "it",
                "jpn": "ja", "kor": "ko", "zho": "zh", "chi": "zh",
                "por": "pt", "rus": "ru", "tur": "tr", "hin": "hi",
                "nld": "nl", "dut": "nl", "swe": "sv", "nor": "no",
                "dan": "da", "fin": "fi", "pol": "pl", "ukr": "uk",
                "heb": "he", "iw": "he", "ind": "id", "in": "id",
                "vie": "vi", "tha": "th", "msa": "ms", "may": "ms"
            ]
            return aliases[primary] ?? primary
        }
        let wanted = canonical(language)
        guard !wanted.isEmpty else { return false }
        return values.contains { canonical($0) == wanted }
    }
}


/// Persists global defaults and per-title overrides separately.
public final class SourcePreferencesStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let defaultsKey: String
    private let overridesKey: String
    private let lock = NSLock()

    public init(defaults: UserDefaults = .standard, namespace: String = "raif.source-preferences") {
        self.defaults = defaults
        self.defaultsKey = namespace + ".defaults"
        self.overridesKey = namespace + ".overrides"
    }

    public func preferences(for contentID: String? = nil) -> SourcePreferences {
        lock.lock(); defer { lock.unlock() }
        if let contentID, let data = defaults.dictionary(forKey: overridesKey)?[contentID] as? Data,
           let value = try? JSONDecoder().decode(SourcePreferences.self, from: data) { return value }
        if let data = defaults.data(forKey: defaultsKey),
           let value = try? JSONDecoder().decode(SourcePreferences.self, from: data) { return value }
        return SourcePreferences()
    }

    public func saveDefaults(_ preferences: SourcePreferences) throws {
        let data = try JSONEncoder().encode(preferences)
        lock.lock(); defer { lock.unlock() }
        defaults.set(data, forKey: defaultsKey)
    }

    public func saveOverride(_ preferences: SourcePreferences, for contentID: String) throws {
        guard !contentID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let data = try JSONEncoder().encode(preferences)
        lock.lock(); defer { lock.unlock() }
        var values = defaults.dictionary(forKey: overridesKey) ?? [:]
        values[contentID] = data
        defaults.set(values, forKey: overridesKey)
    }

    public func removeOverride(for contentID: String) {
        lock.lock(); defer { lock.unlock() }
        var values = defaults.dictionary(forKey: overridesKey) ?? [:]
        values.removeValue(forKey: contentID)
        defaults.set(values, forKey: overridesKey)
    }
}
