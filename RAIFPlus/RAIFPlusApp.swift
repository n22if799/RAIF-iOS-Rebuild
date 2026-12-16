import SwiftUI

@main
struct RAIFPlusApp: App {
    @State private var addons = AddonStore()
    @State private var catalogs = CatalogStore()
    @State private var library = LibraryStore()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(addons)
                .environment(catalogs)
                .environment(library)
                .environment(\.layoutDirection, .rightToLeft)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
