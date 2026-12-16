import Foundation
import Observation

/// The installed add-on list: install by manifest URL, enable, reorder, remove.
/// Persisted in UserDefaults so a relaunch keeps exactly what the user chose.
@Observable
final class AddonStore {
    private(set) var addons: [InstalledAddon] = []
    private(set) var isWorking = false
    var lastError: String?

    private let client = AddonClient()
    private let storageKey = "raif.plus.addons.v2"

    private static let seedURLs = [
        "https://v3-cinemeta.strem.io/manifest.json",
        "https://opensubtitles-v3.strem.io/manifest.json",
        "https://torrentio.strem.fun/manifest.json",
        "https://dearbulut.github.io/iptv/stremio/manifest.json"
    ]

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([InstalledAddon].self, from: data) {
            addons = decoded
        }
    }

    var enabled: [InstalledAddon] { addons.filter(\.isEnabled) }
    var catalogAddons: [InstalledAddon] { enabled.filter { $0.resources.contains("catalog") } }
    var streamAddons: [InstalledAddon] { enabled.filter { $0.resources.contains("stream") } }
    var metaAddons: [InstalledAddon] { enabled.filter { $0.resources.contains("meta") } }

    func addon(id: String) -> InstalledAddon? { addons.first { $0.id == id } }
    func addon(forRemote id: String) -> InstalledAddon? { addons.first { $0.id == id } }

    // MARK: Install

    /// Seeds the registry the first time the app runs. Failures stay silent:
    /// the app is usable offline and the user can retry from settings.
    func seedIfNeeded() async {
        guard addons.isEmpty, UserDefaults.standard.object(forKey: storageKey) == nil else { return }
        for url in Self.seedURLs {
            _ = try? await install(url: url, quiet: true)
        }
        persist()
    }

    @discardableResult
    func install(url raw: String, quiet: Bool = false) async throws -> InstalledAddon {
        if !quiet { isWorking = true; lastError = nil }
        defer { if !quiet { isWorking = false } }

        do {
            let result = try await client.manifest(from: raw)
            let manifest = result.manifest

            if let existing = addons.firstIndex(where: { $0.manifestURL == result.manifestURL.absoluteString }) {
                addons[existing].name = manifest.name
                addons[existing].version = manifest.version
                addons[existing].summary = manifest.description
                addons[existing].resources = manifest.resourceNames
                addons[existing].types = manifest.resolvedTypes
                addons[existing].catalogs = manifest.catalogs ?? []
                addons[existing].isEnabled = true
                persist()
                return addons[existing]
            }

            let installed = InstalledAddon(
                id: manifest.id,
                manifestURL: result.manifestURL.absoluteString,
                transportURL: result.base.absoluteString,
                name: manifest.name,
                version: manifest.version,
                summary: manifest.description,
                resources: manifest.resourceNames,
                types: manifest.resolvedTypes,
                catalogs: manifest.catalogs ?? [],
                isEnabled: true,
                installedAt: Date()
            )
            addons.append(installed)
            persist()
            return installed
        } catch {
            if !quiet { lastError = error.localizedDescription }
            throw error
        }
    }

    // MARK: Mutate

    func setEnabled(_ id: String, _ enabled: Bool) {
        guard let index = addons.firstIndex(where: { $0.id == id }) else { return }
        addons[index].isEnabled = enabled
        persist()
    }

    func remove(_ id: String) {
        addons.removeAll { $0.id == id }
        persist()
    }

    func move(from source: IndexSet, to destination: Int) {
        addons.move(fromOffsets: source, toOffset: destination)
        persist()
    }

    func reload(_ id: String) async {
        guard let addon = addon(id: id) else { return }
        try? await install(url: addon.manifestURL, quiet: true)
    }

    // MARK: Diagnostics

    /// Probes every installed add-on and records latency, HTTP outcome and the
    /// resources it actually answered for. Used by the settings health check.
    func diagnose(_ id: String) async -> AddonHealth {
        guard let addon = addon(id: id) else {
            return AddonHealth(state: .failed, latency: nil, detail: "المستودع غير موجود")
        }

        let started = Date()
        do {
            let result = try await client.manifest(from: addon.manifestURL)
            let latency = Int(Date().timeIntervalSince(started) * 1000)
            let manifest = result.manifest
            let detail = [
                manifest.version.map { "v\($0)" },
                manifest.resourceNames.joined(separator: " · "),
                manifest.resolvedTypes.joined(separator: " · ")
            ]
            .compactMap { $0 }
            .joined(separator: " — ")

            return AddonHealth(state: .ok, latency: latency, detail: detail)
        } catch {
            return AddonHealth(state: .failed, latency: nil, detail: error.localizedDescription)
        }
    }

    func diagnoseAll() async -> [String: AddonHealth] {
        var results: [String: AddonHealth] = [:]
        for addon in addons {
            results[addon.id] = await diagnose(addon.id)
        }
        return results
    }

    func persist() {
        guard let data = try? JSONEncoder().encode(addons) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

struct AddonHealth: Equatable {
    enum State: Equatable { case unknown, checking, ok, failed }

    var state: State
    var latency: Int?
    var detail: String

    var label: String {
        switch state {
        case .unknown: return "لم يُفحص"
        case .checking: return "جارٍ الفحص…"
        case .ok: return latency.map { "سليم · \($0) ms" } ?? "سليم"
        case .failed: return "فشل"
        }
    }
}
