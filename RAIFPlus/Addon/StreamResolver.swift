import Foundation
import Observation
import SwiftUI

/// One title's playable sources, resolved from the installed add-ons.
struct StreamSection: Identifiable {
    let id: String
    let addonName: String
    var sources: [StreamSource]
    var error: String?
    var isLoading: Bool
}

enum StreamResolver {
    /// Turns Stremio stream descriptors into player sources. Direct HTTP(S)
    /// links play immediately; torrents carry the info hash and trackers so the
    /// engine can resolve them on demand.
    static func sources(from items: [StreamItem], addonName: String) -> [StreamSource] {
        items.map { item in
            let quality = StreamResolver.qualityLabel(in: item.summary) ?? "—"

            if let torrent = item.torrentInfo {
                return StreamSource(
                    id: "\(addonName)-\(item.id)",
                    name: addonName,
                    quality: quality,
                    ping: item.name ?? "تورنت",
                    url: URL(string: "https://torrent.local/\(torrent.hash)") ?? URL(fileURLWithPath: "/"),
                    healthy: true,
                    note: item.title,
                    torrentHash: torrent.hash,
                    trackers: torrent.trackers,
                    fileIndex: item.fileIdx
                )
            }

            if let urlString = item.url, item.isPlayable, let url = URL(string: urlString) {
                return StreamSource(
                    id: "\(addonName)-\(item.id)",
                    name: addonName,
                    quality: quality,
                    ping: item.name ?? "مباشر",
                    url: url,
                    healthy: true,
                    note: item.title
                )
            }

            return StreamSource(
                id: "\(addonName)-\(item.id)",
                name: addonName,
                quality: quality,
                ping: item.name ?? "بث",
                url: URL(string: "https://invalid.local/stream") ?? URL(fileURLWithPath: "/"),
                healthy: false,
                note: "لا يحمل رابطًا قابلًا للتشغيل"
            )
        }
    }

    static func qualityLabel(in text: String) -> String? {
        let upper = text.uppercased()
        if upper.contains("2160") || upper.contains("4K") { return "4K" }
        if upper.contains("1080") { return "1080p" }
        if upper.contains("720") { return "720p" }
        if upper.contains("480") { return "480p" }
        if upper.contains("CAM") { return "CAM" }
        return nil
    }
}

@Observable
final class StreamLoader {
    private(set) var sections: [StreamSection] = []
    private(set) var isLoading = false

    private let client = AddonClient()

    func load(title: Title, store: AddonStore, videoID: String? = nil) async {
        guard let remote = title.remote else {
            sections = []
            return
        }
        guard store.addon(forRemote: remote.addonID) != nil else {
            sections = []
            return
        }

        isLoading = true
        let targets = store.streamAddons
        guard !targets.isEmpty else {
            sections = []
            isLoading = false
            return
        }

        let resolvedID = videoID ?? remote.metaID

        let collected = await withTaskGroup(of: StreamSection.self) { group -> [StreamSection] in
            for addon in targets {
                let type = remote.type
                let metaID = resolvedID
                group.addTask { [client] in
                    do {
                        let items = try await client.streams(addon: addon, type: type, id: metaID)
                        return StreamSection(
                            id: addon.id,
                            addonName: addon.name,
                            sources: StreamResolver.sources(from: items, addonName: addon.name),
                            error: nil,
                            isLoading: false
                        )
                    } catch {
                        return StreamSection(
                            id: addon.id,
                            addonName: addon.name,
                            sources: [],
                            error: error.localizedDescription,
                            isLoading: false
                        )
                    }
                }
            }

            var results: [StreamSection] = []
            for await section in group {
                results.append(section)
            }
            return results
        }

        sections = collected.sorted { $0.sources.count > $1.sources.count }
        isLoading = false
    }

    var playableSources: [StreamSource] {
        sections.flatMap { $0.sources.filter { $0.healthy } }
    }
}
