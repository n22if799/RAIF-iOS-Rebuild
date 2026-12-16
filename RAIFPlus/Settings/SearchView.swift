import SwiftUI

struct SearchView: View {
    let onSelect: (Title) -> Void

    @Environment(AddonStore.self) private var addons
    @Environment(CatalogStore.self) private var catalogs
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.ink.ignoresSafeArea()

                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    prompt
                } else if catalogs.isSearching {
                    ProgressView().tint(Theme.dim)
                } else if catalogs.searchResults.isEmpty {
                    Text("لا نتائج في المستودعات المفعّلة")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.dim)
                } else {
                    ScrollView {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 118), spacing: 12)],
                            spacing: 16
                        ) {
                            ForEach(catalogs.searchResults) { title in
                                PosterCard(title: title, width: 118) {
                                    onSelect(title)
                                }
                            }
                        }
                        .padding(Theme.screenPad)
                    }
                }
            }
            .searchable(text: $query, prompt: "ابحث في المستودعات")
            .onSubmit(of: .search) {
                Task { await catalogs.search(query, using: addons) }
            }
            .onChange(of: query) { _, value in
                if value.isEmpty { catalogs.clearSearch() }
            }
            .navigationTitle("بحث")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("إغلاق") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .toolbarBackground(Theme.ink, for: .navigationBar)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    private var prompt: some View {
        VStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Theme.dim2)
            Text("اكتب حرفين على الأقل")
                .font(.system(size: 13))
                .foregroundStyle(Theme.dim)
            Text("\(addons.catalogAddons.count) مستودع مفعّل")
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim2)
        }
    }
}
