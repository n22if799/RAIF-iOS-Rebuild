import SwiftUI

/// Poster artwork: the remote image when the add-on supplied one, the
/// procedural still otherwise.
struct PosterImage: View {
    let title: Title

    var body: some View {
        ZStack {
            ArtworkView(palette: title.palette)
            if let url = title.posterURL {
                AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 0.25))) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    }
                }
            }
        }
        .clipped()
    }
}
struct ArtworkView: View {
    let palette: Palette

    var body: some View {
        GeometryReader { proxy in
            let scene = palette.scene
            let width = proxy.size.width
            let height = proxy.size.height
            let unit = min(width, height)
            let sunSize = unit * scene.sunRadius * 2.2

            ZStack {
                LinearGradient(stops: scene.sky, startPoint: .top, endPoint: .bottom)

                RadialGradient(
                    colors: [scene.glow.opacity(0.40), scene.glow.opacity(0)],
                    center: scene.sun,
                    startRadius: 0,
                    endRadius: unit * 1.05
                )

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [scene.sunCore, scene.sunCore.opacity(0.55), scene.sunCore.opacity(0)],
                            center: .center,
                            startRadius: 0,
                            endRadius: sunSize / 2
                        )
                    )
                    .frame(width: sunSize, height: sunSize)
                    .position(x: width * scene.sun.x, y: height * scene.sun.y)

                Rectangle()
                    .fill(scene.horizonLine)
                    .frame(height: max(1, height * 0.0018))
                    .position(x: width / 2, y: height * scene.horizon)

                RadialGradient(
                    colors: [Color.clear, Color.black.opacity(0.55)],
                    center: .center,
                    startRadius: unit * 0.42,
                    endRadius: unit * 1.15
                )
            }
        }
        .background(Theme.ink)
        .accessibilityHidden(true)
    }
}
