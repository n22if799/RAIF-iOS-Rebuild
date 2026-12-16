import Foundation
import Observation

struct CatalogRow: Identifiable {
    let id: String
    let addonID: String
    let addonName: String
    let title: String
    var titles: [Title]
    var error: String?
    var isLoading: Bool
}

struct CatalogOutcome: Sendable {
    let rowID: String
    let titles: [Title]
    let error: String?
}

/// Loads catalog rows from every enabled catalog add-on, plus search.
@Observable
final class CatalogStore {
    private(set) var rows: [CatalogRow] = []
    private(set) var isReloading = false
    private(set) var searchResults: [Title] = []
    private(set) var isSearching = false
    var searchError: String?

    private let client = AddonClient()

    /// Two catalogs per add-on keeps the home screen curated rather than endless.
    private let catalogsPerAddon = 2
    private let itemsPerCatalog = 20

    func reload(using store: AddonStore) async {
        guard !isReloading else { return }
        isReloading = true

        let addons = store.catalogAddons
        var newRows: [CatalogRow] = []

        for addon in addons {
            let catalogs = Array(addon.catalogs.filter { $0.type != "tv" || true }.prefix(catalogsPerAddon))
            for catalog in catalogs {
                let rowID = "\(addon.id)|\(catalog.type)|\(catalog.id)"
                newRows.append(
                    CatalogRow(
                        id: rowID,
                        addonID: addon.id,
                        addonName: addon.name,
                        title: catalog.displayName,
                        titles: [],
                        error: nil,
                        isLoading: true
                    )
                )
            }
        }

        rows = newRows

        await withTaskGroup(of: CatalogOutcome.self) { group in
            for addon in addons {
                for catalog in addon.catalogs.prefix(catalogsPerAddon) {
                    let rowID = "\(addon.id)|\(catalog.type)|\(catalog.id)"
                    let addonRef = addon
                    let type = catalog.type
                    let catalogID = catalog.id
                    group.addTask { [client] in
                        do {
                            let metas = try await client.catalog(
                                addon: addonRef,
                                type: type,
                                id: catalogID
                            )
                            let titles = metas.prefix(200).map { Title(preview: $0, addonID: addonRef.id) }
                            return CatalogOutcome(rowID: rowID, titles: Array(titles), error: nil)
                        } catch {
                            return CatalogOutcome(rowID: rowID, titles: [], error: error.localizedDescription)
                        }
                    }
                }
            }

            for await outcome in group {
                guard let index = rows.firstIndex(where: { $0.id == outcome.rowID }) else { continue }
                if let error = outcome.error {
                    rows[index].error = error
                    rows[index].isLoading = false
                } else {
                    rows[index].titles = Array(outcome.titles.prefix(itemsPerCatalog))
                    rows[index].isLoading = false
                }
            }
        }

        rows = rows.filter { $0.error == nil || !$0.titles.isEmpty }
        isReloading = false
    }

    func search(_ query: String, using store: AddonStore) async {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count > 1 else {
            searchResults = []
            return
        }

        isSearching = true
        searchError = nil
        let addons = store.catalogAddons

        var collected: [Title] = []
        await withTaskGroup(of: [Title].self) { group in
            for addon in addons {
                guard let catalog = addon.catalogs.first(where: { $0.supportsSearch }) ?? addon.catalogs.first else {
                    continue
                }
                group.addTask { [client] in
                    let metas = (try? await client.catalog(
                        addon: addon,
                        type: catalog.type,
                        id: catalog.id,
                        extras: ["search": term]
                    )) ?? []
                    return metas.map { Title(preview: $0, addonID: addon.id) }
                }
            }
            for await titles in group {
                collected.append(contentsOf: titles)
            }
        }

        var seen = Set<String>()
        searchResults = collected.filter { seen.insert($0.id).inserted }
        isSearching = false
    }

    func clearSearch() {
        searchResults = []
        searchError = nil
    }
}
