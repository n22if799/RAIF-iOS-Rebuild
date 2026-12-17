import Foundation

// MARK: - Manifest

/// Stremio add-on manifest. `resources` may be plain strings or objects, so it
/// decodes through `ManifestResource`; every other field is tolerated as optional.
struct AddonManifest: Codable, Hashable {
    let id: String
    let version: String?
    let name: String
    let description: String?
    let logo: String?
    let resources: [ManifestResource]
    let types: [String]?
    let catalogs: [ManifestCatalog]?
    let idPrefixes: [String]?

    var resourceNames: [String] { resources.map(\.name) }
    var resolvedTypes: [String] {
        if let types, !types.isEmpty { return types }
        return Array(Set((catalogs ?? []).map(\.type))).sorted()
    }
    var supportsCatalogs: Bool { resourceNames.contains("catalog") }
    var supportsMeta: Bool { resourceNames.contains("meta") }
    var supportsStreams: Bool { resourceNames.contains("stream") }
    var supportsSubtitles: Bool { resourceNames.contains("subtitles") }
}

struct ManifestResource: Codable, Hashable {
    let name: String

    private struct Object: Codable { let name: String }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let plain = try? container.decode(String.self) {
            name = plain
            return
        }
        name = try container.decode(Object.self).name
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}

struct ManifestCatalog: Codable, Hashable, Identifiable {
    let type: String
    let id: String
    let name: String?
    let extra: [ManifestExtra]?

    var displayName: String { name ?? id }
    var supportsSearch: Bool { (extra ?? []).contains { $0.name == "search" } }
}

struct ManifestExtra: Codable, Hashable {
    let name: String
    let isRequired: Bool?
    let options: [String]?

    enum CodingKeys: String, CodingKey {
        case name
        case isRequired = "required"
        case options
    }
}

// MARK: - Catalog and meta

struct MetaPreview: Codable, Identifiable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let imdbRating: String?
    let genres: [String]?
    /// Cinemeta ships both `genres` and `genre`; accept either.
    let genre: [String]?

    var allGenres: [String] { genres ?? genre ?? [] }
}

struct MetaDetail: Codable, Hashable {
    let id: String
    let type: String
    let name: String
    let poster: String?
    let background: String?
    let description: String?
    let releaseInfo: String?
    let runtime: String?
    let imdbRating: String?
    let genres: [String]?
    let genre: [String]?
    let cast: [String]?
    let director: [String]?
    let videos: [VideoItem]?

    var allGenres: [String] { genres ?? genre ?? [] }

    /// Episodes grouped by season, ignoring trailers and featurettes.
    var seasons: [SeasonGroup] {
        guard let videos, !videos.isEmpty else { return [] }
        let episodes = videos.filter { $0.season != nil && $0.episode != nil }
        let grouped = Dictionary(grouping: episodes) { $0.season ?? 0 }
        return grouped
            .map { season, items in
                SeasonGroup(
                    id: season,
                    number: season,
                    episodes: items.sorted { ($0.episode ?? 0) < ($1.episode ?? 0) }
                )
            }
            .sorted { $0.number < $1.number }
    }

    var isSeries: Bool { type.lowercased() == "series" }
}

struct VideoItem: Codable, Hashable, Identifiable {
    let id: String
    let title: String?
    let season: Int?
    let episode: Int?
    let released: String?
    let thumbnail: String?
    let overview: String?

    var label: String {
        if let season, let episode {
            return "الحلقة \(episode)"
        }
        return title ?? id
    }

    var episodeLine: String {
        [season.map { "موسم \($0)" }, episode.map { "حلقة \($0)" }, released]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

struct SeasonGroup: Identifiable, Hashable {
    let id: Int
    let number: Int
    let episodes: [VideoItem]

    var label: String { number == 0 ? "حلقات خاصة" : "الموسم \(number)" }
}

struct CatalogResponse: Codable {
    let metas: [MetaPreview]?
}

struct MetaResponse: Codable {
    let meta: MetaDetail?
}

// MARK: - Streams

struct StreamItem: Codable, Identifiable, Hashable {
    let name: String?
    let title: String?
    let url: String?
    let externalUrl: String?
    let infoHash: String?
    let fileIdx: Int?
    let behaviorHints: StreamHints?
    /// Torrent add-ons put the tracker list here rather than in a magnet.
    let sources: [String]?

    var id: String {
        if let url { return url }
        if let infoHash { return "\(infoHash)#\(fileIdx ?? 0)" }
        return title ?? UUID().uuidString
    }

    var isPlayable: Bool {
        if infoHash != nil { return true }
        guard let url else { return false }
        return url.hasPrefix("http://") || url.hasPrefix("https://") || url.hasPrefix("magnet:")
    }

    var isTorrent: Bool { infoHash != nil || (url?.hasPrefix("magnet:") ?? false) }

    var summary: String {
        [name, title].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Info hash and trackers, whether the add-on used `infoHash` or a magnet.
    var torrentInfo: (hash: String, trackers: [String])? {
        if let magnet = url.flatMap(MagnetLink.parse) {
            return (magnet.infoHash.hexString, magnet.trackers)
        }
        guard let infoHash else { return nil }
        let trackerList = (sources ?? [])
            .filter { $0.hasPrefix("tracker:") }
            .map { String($0.dropFirst("tracker:".count)) }
        return (infoHash.lowercased(), trackerList)
    }
}

struct StreamHints: Codable, Hashable {
    let notWebReady: Bool?
    let bingeGroup: String?
    let proxyHeaders: ProxyHeaders?

    struct ProxyHeaders: Codable, Hashable {
        let request: [String: String]?
    }
}

struct StreamResponse: Codable {
    let streams: [StreamItem]?
}

// MARK: - Subtitles

struct SubtitleEntry: Codable, Hashable, Identifiable {
    let id: String
    let url: String
    let lang: String
}

struct SubtitlesResponse: Codable {
    let subtitles: [SubtitleEntry]?
}

// MARK: - Installed add-on

struct InstalledAddon: Identifiable, Codable, Hashable {
    var id: String
    var manifestURL: String
    var transportURL: String
    var name: String
    var version: String?
    var summary: String?
    var resources: [String]
    var types: [String]
    var catalogs: [ManifestCatalog]
    var isEnabled: Bool
    var installedAt: Date

    var manifest: URL? { URL(string: manifestURL) }
    var base: URL? { URL(string: transportURL) }

    var badge: String {
        var parts: [String] = []
        if resources.contains("catalog") { parts.append("كتالوج") }
        if resources.contains("meta") { parts.append("ميتا") }
        if resources.contains("stream") { parts.append("بث") }
        if resources.contains("subtitles") { parts.append("ترجمة") }
        return parts.isEmpty ? "غير معروف" : parts.joined(separator: " · ")
    }
}
