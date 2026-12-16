import SwiftUI

struct LibraryView: View {
    let onSelect: (Title) -> Void
    let onPlay: (Title) -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.ink.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        Picker("", selection: $tab) {
                            Text("قائمتي").tag(0)
                            Text("متابعة").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .padding(.top, 6)

                        if tab == 0 {
                            watchlistContent
                        } else {
                            continueContent
                        }
                    }
                    .padding(.horizontal, Theme.screenPad)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("مكتبتي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("إغلاق") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !library.history.isEmpty {
                        Menu {
                            Button("مسح سجل المشاهدة", role: .destructive) {
                                library.clearHistory()
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundStyle(Theme.dim)
                        }
                    }
                }
            }
            .toolbarBackground(Theme.ink, for: .navigationBar)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var watchlistContent: some View {
        if library.watchlist.isEmpty {
            empty(
                icon: "bookmark",
                title: "قائمتك فارغة",
                detail: "أضف عنوانًا من صفحة التفاصيل بزر + ليظهر هنا."
            )
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 16) {
                ForEach(library.watchlist) { title in
                    PosterCard(title: title, width: 110) { onSelect(title) }
                        .contextMenu {
                            Button("إزالة من قائمتي", role: .destructive) {
                                library.removeFromList(title)
                            }
                        }
                }
            }
        }
    }

    @ViewBuilder
    private var continueContent: some View {
        if library.history.isEmpty {
            empty(
                icon: "clock.arrow.circlepath",
                title: "لا يوجد سجل مشاهدة",
                detail: "سيُحفظ موضعك تلقائيًا عند إغلاق المشغّل."
            )
        } else {
            VStack(spacing: 10) {
                ForEach(library.history) { entry in
                    Button {
                        onPlay(entry.title)
                    } label: {
                        HStack(spacing: 12) {
                            PosterImage(title: entry.title)
                                .frame(width: 54, height: 81)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.white.opacity(0.07), lineWidth: 1)
                                )

                            VStack(alignment: .leading, spacing: 6) {
                                Text(entry.title.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(1)

                                Text(entry.title.metaLine)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.dim2)
                                    .lineLimit(1)

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.12)).frame(height: 3)
                                        Capsule()
                                            .fill(Theme.accent)
                                            .frame(width: max(2, geo.size.width * entry.progress), height: 3)
                                    }
                                }
                                .frame(height: 3)

                                Text(entry.remainingLabel)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.dim)
                            }

                            Spacer(minLength: 0)

                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(Theme.text.opacity(0.85))
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("إزالة من السجل", role: .destructive) {
                            library.removeHistory(entry.title)
                        }
                    }
                }
            }
        }
    }

    private func empty(icon: String, title: String, detail: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.dim2)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text(detail)
                .font(.system(size: 12))
                .foregroundStyle(Theme.dim2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}
