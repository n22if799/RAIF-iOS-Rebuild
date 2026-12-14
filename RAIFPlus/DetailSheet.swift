import SwiftUI

struct DetailSheet: View {
    let title: Title
    let onPlay: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottom) {
                    ArtworkView(palette: title.palette)
                        .frame(height: 250)
                        .clipped()

                    LinearGradient(
                        colors: [Theme.surface.opacity(0), Theme.surface],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 120)
                }

                VStack(alignment: .leading, spacing: 16) {
                    Text(title.name)
                        .font(Theme.display(30))
                        .foregroundStyle(Theme.text)

                    HStack(spacing: 8) {
                        Text(title.year)
                        Circle().fill(Theme.dim2).frame(width: 3, height: 3)
                        Text(title.genre)
                        Circle().fill(Theme.dim2).frame(width: 3, height: 3)
                        Text(title.duration)
                        Text("4K HDR")
                            .font(.system(size: 10.5, weight: .medium))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.lineStrong, lineWidth: 1))
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.dim)

                    Text(title.synopsis)
                        .font(.system(size: 14))
                        .lineSpacing(7)
                        .foregroundStyle(Theme.text.opacity(0.75))

                    HStack(spacing: 8) {
                        statusChip("مباشر", color: Theme.ok)
                        statusChip("عربي · ترجمة", color: Theme.ok)
                        statusChip("P2P غير مستقر", color: Theme.warn)
                    }

                    HStack(spacing: 10) {
                        Button(action: onPlay) {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill").font(.system(size: 14, weight: .semibold))
                                Text("تشغيل الآن").font(.system(size: 15, weight: .semibold))
                            }
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Theme.text))
                        }
                        .buttonStyle(.plain)

                        Button {
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Theme.text)
                                .frame(width: 52, height: 50)
                                .background(Circle().fill(Color.white.opacity(0.08)))
                                .overlay(Circle().stroke(Theme.lineStrong, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("أضف إلى قائمتي")
                    }
                    .padding(.top, 4)
                }
                .padding(.horizontal, Theme.screenPad)
                .padding(.bottom, 40)
                .padding(.top, 4)
            }
        }
        .background(Theme.surface)
    }

    private func statusChip(_ text: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 11.5))
        }
        .foregroundStyle(Theme.dim)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
    }
}
