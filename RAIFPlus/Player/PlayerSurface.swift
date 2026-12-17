import AVFoundation
import SwiftUI
import UIKit

/// Hosts the AVPlayerLayer that PiP is built on.
struct PlayerSurface: UIViewRepresentable {
    let model: PlayerModel

    func makeUIView(context: Context) -> PlayerLayerHostView {
        let view = PlayerLayerHostView()
        view.backgroundColor = .black
        view.playerLayer.player = model.player
        view.playerLayer.videoGravity = model.aspect
        model.attach(layer: view.playerLayer)
        return view
    }

    func updateUIView(_ view: PlayerLayerHostView, context: Context) {
        if view.playerLayer.player !== model.player {
            view.playerLayer.player = model.player
        }
        view.playerLayer.videoGravity = model.aspect
        model.attach(layer: view.playerLayer)
    }
}

final class PlayerLayerHostView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    /// `layerClass` is AVPlayerLayer for this view, so the cast cannot fail.
    var playerLayer: AVPlayerLayer {
        guard let layer = layer as? AVPlayerLayer else {
            return AVPlayerLayer()
        }
        return layer
    }
}
