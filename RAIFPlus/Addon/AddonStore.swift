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
    private let seedKey = "raif.plus.addonSeedVersion"

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([InstalledAddon].self, from: data) {
            addons = Self.deduplicated(decoded)
        }
    }

    /// One entry per install link, keeping the first.
    private static func deduplicated(_ list: [InstalledAddon]) -> [InstalledAddon] {
        var seen = Set<String>()
        return list.filter { seen.insert($0.manifestURL).inserted }
    }

    /// A manifest id is shared by every configured link of the same provider, so
    /// the stored id adds a stable suffix of the link to keep entries distinct.
    private func uniqueID(for manifestID: String, url: String) -> String {
        guard addons.contains(where: { $0.id == manifestID }) else { return manifestID }
        // FNV-1a: `String.hashValue` is seeded per process and would change
        // between launches, duplicating entries on every re-seed.
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in url.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return "\(manifestID)#\(hash % 100_000)"
    }

    var enabled: [InstalledAddon] { addons.filter(\.isEnabled) }
    var catalogAddons: [InstalledAddon] { enabled.filter { $0.resources.contains("catalog") } }
    var streamAddons: [InstalledAddon] { enabled.filter { $0.resources.contains("stream") } }
    var metaAddons: [InstalledAddon] { enabled.filter { $0.resources.contains("meta") } }

    func addon(id: String) -> InstalledAddon? { addons.first { $0.id == id } }
    func addon(forRemote id: String) -> InstalledAddon? { addons.first { $0.id == id } }

    // MARK: Install

    /// Installs the bundled list once per `AddonCatalog.seedVersion`. Entries
    /// are matched by exact manifest URL, so re-running the seed refreshes them
    /// instead of duplicating, while two different configured links to the same
    /// provider stay separate as the user gave them.
    func seedIfNeeded() async {
        let installedSeed = UserDefaults.standard.integer(forKey: seedKey)
        guard addons.isEmpty || installedSeed < AddonCatalog.seedVersion else { return }

        isWorking = true
        for url in AddonCatalog.seedManifestURLs {
            _ = try? await install(url: url, quiet: true)
        }
        isWorking = false
        UserDefaults.standard.set(AddonCatalog.seedVersion, forKey: seedKey)
        persist()
    }

    @discardableResult
    func install(url raw: String, quiet: Bool = false) async throws -> InstalledAddon {
        if !quiet { isWorking = true; lastError = nil }
        defer { if !quiet { isWorking = false } }

        do {
            let result = try await client.manifest(from: raw)
            let manifest = result.manifest

            // Same link, already installed: refresh it in place.
            if let existing = addons.firstIndex(where: {
                $0.manifestURL == result.manifestURL.absoluteString
            }) {
                addons[existing].name = manifest.name
                addons[existing].version = manifest.version
                addons[existing].summary = manifest.description
                addons[existing].resources = manifest.resourceNames
                addons[existing].types = manifest.resolvedTypes
                addons[existing].catalogs = manifest.catalogs ?? []
                addons[existing].transportURL = result.base.absoluteString
                addons[existing].isEnabled = true
                persist()
                return addons[existing]
            }

            let installed = InstalledAddon(
                id: uniqueID(for: manifest.id, url: result.manifestURL.absoluteString),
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
