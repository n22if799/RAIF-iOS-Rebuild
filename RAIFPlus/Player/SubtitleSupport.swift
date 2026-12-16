import Foundation

struct SubtitleCue: Identifiable, Equatable {
    let id: Int
    let start: Double
    let end: Double
    let text: String
}

/// Fetches the subtitle list from the installed add-ons, downloads the chosen
/// track and turns it into timed cues the player can draw itself.
struct SubtitleLoader {
    private let client = AddonClient()

    func load(title: Title, addons: [InstalledAddon], language: String) async -> [SubtitleCue] {
        guard let remote = title.remote else { return [] }
        let providers = addons.filter { $0.resources.contains("subtitles") }
        guard !providers.isEmpty else { return [] }

        for addon in providers {
            guard let entries = try? await client.subtitles(addon: addon, type: remote.type, id: remote.metaID),
                  !entries.isEmpty else { continue }

            let preferred = entries.first { $0.lang.lowercased().hasPrefix(language.lowercased()) } ?? entries[0]
            guard let url = URL(string: preferred.url) else { continue }
            guard let (data, _) = try? await URLSession.shared.data(from: url) else { continue }
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { continue }

            let cues = SubtitleParser.parse(text)
            if !cues.isEmpty { return cues }
        }
        return []
    }
}

enum SubtitleParser {
    static func parse(_ raw: String) -> [SubtitleCue] {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var cues: [SubtitleCue] = []
        var index = 0

        for block in normalized.components(separatedBy: "\n\n") {
            let lines = block
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard lines.count >= 2 else { continue }

            guard let timingLine = lines.first(where: { $0.contains("-->") }) else { continue }
            let parts = timingLine.components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = time(from: parts[0]),
                  let end = time(from: parts[1]) else { continue }

            let textLines = lines.filter { $0 != timingLine && Int($0) == nil }
            let text = textLines
                .joined(separator: "\n")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            index += 1
            cues.append(SubtitleCue(id: index, start: start, end: end, text: text))
        }

        return cues.sorted { $0.start < $1.start }
    }

    static func time(from raw: String) -> Double? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespaces)
            .components(separatedBy: " ")[0]
            .replacingOccurrences(of: ",", with: ".")

        let parts = cleaned.components(separatedBy: ":")
        guard parts.count >= 2 else { return nil }

        var seconds: Double = 0
        for (offset, part) in parts.enumerated() {
            guard let value = Double(part) else { return nil }
            let power = parts.count - 1 - offset
            seconds += value * pow(60, Double(power))
        }
        return seconds
    }
}
