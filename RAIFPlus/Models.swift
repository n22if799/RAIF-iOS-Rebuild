import SwiftUI

struct Title: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let year: String
    let genre: String
    let duration: String
    let synopsis: String
    let palette: Palette
    var posterURL: URL?
    var backgroundURL: URL?
    var remote: RemoteRef?

    init(
        id: String,
        name: String,
        year: String,
        genre: String,
        duration: String,
        synopsis: String,
        palette: Palette,
        posterURL: URL? = nil,
        backgroundURL: URL? = nil,
        remote: RemoteRef? = nil
    ) {
        self.id = id
        self.name = name
        self.year = year
        self.genre = genre
        self.duration = duration
        self.synopsis = synopsis
        self.palette = palette
        self.posterURL = posterURL
        self.backgroundURL = backgroundURL
        self.remote = remote
    }

    /// Bridges a Stremio catalog item into the app's own title model.
    init(preview: MetaPreview, addonID: String) {
        let genres = preview.allGenres
        self.init(
            id: "\(addonID)|\(preview.type)|\(preview.id)",
            name: preview.name,
            year: preview.releaseInfo ?? "",
            genre: genres.first ?? preview.type,
            duration: "",
            synopsis: preview.description ?? "",
            palette: Palette.fallback(for: preview.id),
            posterURL: preview.poster.flatMap(URL.init(string:)),
            backgroundURL: (preview.background ?? preview.poster).flatMap(URL.init(string:)),
            remote: RemoteRef(addonID: addonID, type: preview.type, metaID: preview.id)
        )
    }

    var metaLine: String {
        [year, genre].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct RemoteRef: Hashable, Codable {
    let addonID: String
    let type: String
    let metaID: String

    /// Series need a video id for streams: `tt1234:1:3`.
    func videoID(season: Int?, episode: Int?) -> String {
        guard let season, let episode else { return metaID }
        return "\(metaID):\(season):\(episode)"
    }
}

struct Shelf: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let titles: [Title]
}

/// Each palette is a small composition: sky, light source, horizon line.
enum Palette: String, Hashable, CaseIterable, Codable {
    case sunset, fog, dune, night, field, dusk

    /// Deterministic fallback so every remote title still gets artwork.
    static func fallback(for seed: String) -> Palette {
        let sum = seed.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        let all = Palette.allCases
        return all[abs(sum) % all.count]
    }

    var scene: ArtScene {
        switch self {
        case .sunset:
            return ArtScene(
                sky: [
                    .init(color: Color(hex: 0x241B3C), location: 0.00),
                    .init(color: Color(hex: 0x3D2749), location: 0.26),
                    .init(color: Color(hex: 0x7D4247), location: 0.42),
                    .init(color: Color(hex: 0xB06045), location: 0.51),
                    .init(color: Color(hex: 0x3A2030), location: 0.58),
                    .init(color: Color(hex: 0x241726), location: 0.70),
                    .init(color: Color(hex: 0x120D16), location: 0.84),
                    .init(color: Color(hex: 0x08070B), location: 1.00)
                ],
                sun: UnitPoint(x: 0.64, y: 0.40),
                sunRadius: 0.10,
                sunCore: Color(hex: 0xFFE8C6),
                glow: Color(hex: 0xFF9E6E),
                horizon: 0.552,
                horizonLine: Color(hex: 0xFFCEA4).opacity(0.16)
            )
        case .fog:
            return ArtScene(
                sky: [
                    .init(color: Color(hex: 0x081115), location: 0.00),
                    .init(color: Color(hex: 0x14262C), location: 0.40),
                    .init(color: Color(hex: 0x163038), location: 0.58),
                    .init(color: Color(hex: 0x070C0F), location: 1.00)
                ],
                sun: UnitPoint(x: 0.46, y: 0.58),
                sunRadius: 0.07,
                sunCore: Color(hex: 0xCFEFF5),
                glow: Color(hex: 0x7FB3BC),
                horizon: 0.60,
                horizonLine: Color(hex: 0xBFE6EA).opacity(0.10)
            )
        case .dune:
            return ArtScene(
                sky: [
                    .init(color: Color(hex: 0x1D1410), location: 0.00),
                    .init(color: Color(hex: 0x4A2C1C), location: 0.32),
                    .init(color: Color(hex: 0x8A5227), location: 0.50),
                    .init(color: Color(hex: 0x3A2314), location: 0.64),
                    .init(color: Color(hex: 0x0B0806), location: 1.00)
                ],
                sun: UnitPoint(x: 0.34, y: 0.32),
                sunRadius: 0.09,
                sunCore: Color(hex: 0xFFC478),
                glow: Color(hex: 0xFF9A4D),
                horizon: 0.52,
                horizonLine: Color(hex: 0xFFBA78).opacity(0.12)
            )
        case .night:
            return ArtScene(
                sky: [
                    .init(color: Color(hex: 0x0A1020), location: 0.00),
                    .init(color: Color(hex: 0x142241), location: 0.40),
                    .init(color: Color(hex: 0x1C3350), location: 0.53),
                    .init(color: Color(hex: 0x0A1220), location: 0.62),
                    .init(color: Color(hex: 0x06080D), location: 1.00)
                ],
                sun: UnitPoint(x: 0.34, y: 0.24),
                sunRadius: 0.035,
                sunCore: Color(hex: 0xE8F2FF),
                glow: Color(hex: 0xA8C4F0),
                horizon: 0.53,
                horizonLine: Color(hex: 0xAAC8F0).opacity(0.12)
            )
        case .field:
            return ArtScene(
                sky: [
                    .init(color: Color(hex: 0x131810), location: 0.00),
                    .init(color: Color(hex: 0x2B3524), location: 0.34),
                    .init(color: Color(hex: 0x5C6440), location: 0.52),
                    .init(color: Color(hex: 0x1D2317), location: 0.64),
                    .init(color: Color(hex: 0x080A07), location: 1.00)
                ],
                sun: UnitPoint(x: 0.70, y: 0.38),
                sunRadius: 0.075,
                sunCore: Color(hex: 0xECE8BE),
                glow: Color(hex: 0xD6D2A0),
                horizon: 0.56,
                horizonLine: Color(hex: 0xD6D6A8).opacity(0.10)
            )
        case .dusk:
            return ArtScene(
                sky: [
                    .init(color: Color(hex: 0x1A1026), location: 0.00),
                    .init(color: Color(hex: 0x3A1F45), location: 0.38),
                    .init(color: Color(hex: 0x73405F), location: 0.56),
                    .init(color: Color(hex: 0x1C1024), location: 0.66),
                    .init(color: Color(hex: 0x08060B), location: 1.00)
                ],
                sun: UnitPoint(x: 0.26, y: 0.28),
                sunRadius: 0.05,
                sunCore: Color(hex: 0xFFBEDC),
                glow: Color(hex: 0xC87FA8),
                horizon: 0.64,
                horizonLine: Color(hex: 0xE0A8C8).opacity(0.10)
            )
        }
    }
}

struct ArtScene {
    let sky: [Gradient.Stop]
    let sun: UnitPoint
    let sunRadius: CGFloat
    let sunCore: Color
    let glow: Color
    let horizon: CGFloat
    let horizonLine: Color
}
