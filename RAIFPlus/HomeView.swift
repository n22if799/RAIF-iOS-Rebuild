import SwiftUI

struct HomeView: View {
    @State private var selected: Title?
    @State private var playing: Title?

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HeroView(
                        title: SampleContent.featured,
                        height: geo.size.height * 0.78 + geo.safeAreaInsets.top,
                        onPlay: { playing = SampleContent.featured },
                        onInfo: { selected = SampleContent.featured }
                    )

                    ForEach(SampleContent.shelves) { shelf in
                        ShelfView(shelf: shelf) { title in
                            selected = title
                        }
                    }

                    Color.clear.frame(height: 48)
                }
            }
            .ignoresSafeArea(edges: .top)
            .background(Theme.ink)
            .overlay(alignment: .top) {
                TopBar().padding(.top, geo.safeAreaInsets.top)
            }
        }
        .background(Theme.ink)
        .sheet(item: $selected) { title in
            DetailSheet(title: title) {
                selected = nil
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    playing = title
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
                .presentationBackground(Theme.surface)
        }
        .fullScreenCover(item: $playing) { title in
            PlayerView(title: title)
        }
    }
}

// MARK: - Top bar

private struct TopBar: View {
    var body: some View {
        HStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("RAIF")
                    .font(.system(size: 15, weight: .bold))
                    .kerning(2.8)
                Text("PLUS")
                    .font(.system(size: 15, weight: .light))
                    .kerning(3.2)
                    .foregroundStyle(Theme.dim)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("RAIF PLUS")

            Spacer()

            HStack(spacing: 0) {
                circleButton("magnifyingglass", label: "بحث")
                circleButton("plus", label: "قائمتي")
                circleButton("info.circle", label: "معلومات")
            }
        }
        .padding(.horizontal, Theme.screenPad)
        .padding(.vertical, 10)
        .background(
            LinearGradient(colors: [Theme.ink.opacity(0.9), Theme.ink.opacity(0)], startPoint: .top, endPoint: .bottom)
        )
    }

    private func circleButton(_ symbol: String, label: String) -> some View {
        Button {
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(Theme.text)
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Hero

private struct HeroView: View {
    let title: Title
    let height: CGFloat
    let onPlay: () -> Void
    let onInfo: () -> Void

    @State private var drifting = false

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ArtworkView(palette: title.palette)
                .scaleEffect(drifting ? 1.12 : 1.02)
                .animation(.easeInOut(duration: 38).repeatForever(autoreverses: true), value: drifting)

            LinearGradient(
                stops: [
                    .init(color: Theme.ink, location: 0.0),
                    .init(color: Theme.ink.opacity(0.72), location: 0.30),
                    .init(color: Theme.ink.opacity(0.10), location: 0.74),
                    .init(color: Theme.ink.opacity(0.0), location: 1.0)
                ],
                startPoint: .bottom,
                endPoint: .top
            )

            LinearGradient(
                colors: [Theme.ink.opacity(0.85), Theme.ink.opacity(0)],
                startPoint: .trailing,
                endPoint: .leading
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Rectangle()
                        .fill(Theme.accent)
                        .frame(width: 18, height: 1)
                    Text("إنتاج RAIF الأصلي")
                        .font(Theme.eyebrow)
                        .kerning(2.2)
                        .foregroundStyle(Theme.accent)
                }
                .padding(.bottom, 14)

                Text(title.name)
                    .font(Theme.display(52))
                    .foregroundStyle(Theme.text)
                    .lineSpacing(-2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 12)

                HStack(spacing: 9) {
                    Text(title.year)
                    dot
                    Text(title.genre)
                    dot
                    Text(title.duration)
                    tag("4K HDR")
                    tag("Dolby 5.1")
                }
                .font(.system(size: 13))
                .foregroundStyle(Theme.dim)
                .padding(.bottom, 14)

                Text(title.synopsis)
                    .font(.system(size: 15))
                    .lineSpacing(6)
                    .foregroundStyle(Theme.text.opacity(0.78))
                    .lineLimit(3)
                    .frame(maxWidth: 460, alignment: .leading)
                    .padding(.bottom, 24)

                HStack(spacing: 10) {
                    Button(action: onPlay) {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill").font(.system(size: 14, weight: .semibold))
                            Text("تشغيل").font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.text))
                    }
                    .buttonStyle(.plain)

                    Button(action: onInfo) {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle").font(.system(size: 14, weight: .medium))
                            Text("التفاصيل").font(.system(size: 15, weight: .medium))
                        }
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                        .overlay(Capsule().stroke(Theme.lineStrong, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Theme.screenPad)
            .padding(.bottom, 44)
        }
        .frame(height: height)
        .clipped()
        .onAppear { drifting = true }
    }

    private var dot: some View {
        Circle().fill(Theme.dim2).frame(width: 3, height: 3)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .kerning(0.6)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(Theme.lineStrong, lineWidth: 1)
            )
    }
}

// MARK: - Shelves

private struct ShelfView: View {
    let shelf: Shelf
    let onSelect: (Title) -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(shelf.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(shelf.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.dim2)
                }

                Spacer()

                HStack(spacing: 4) {
                    Text("الكل")
                    Image(systemName: "chevron.left").font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, Theme.screenPad)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(shelf.titles) { title in
                        PosterCard(title: title, width: sizeClass == .regular ? 168 : 138) {
                            onSelect(title)
                        }
                    }
                }
                .padding(.horizontal, Theme.screenPad)
                .padding(.vertical, 4)
            }
        }
        .padding(.top, 28)
    }
}

private struct PosterCard: View {
    let title: Title
    let width: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                ArtworkView(palette: title.palette)
                    .frame(width: width, height: width * 1.5)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
                            .stroke(Color.white.opacity(0.07), lineWidth: 1)
                    )
                    .overlay(alignment: .bottom) {
                        Text(title.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(
                                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                            )
                            .clipShape(
                                UnevenRoundedRectangle(
                                    bottomLeadingRadius: Theme.Radius.medium,
                                    bottomTrailingRadius: Theme.Radius.medium,
                                    style: .continuous
                                )
                            )
                    }

                Text(title.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)

                Text("\(title.year) · \(title.genre)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim2)
                    .lineLimit(1)
            }
            .frame(width: width, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title.name)، \(title.year)، \(title.genre)")
    }
}
