import SwiftUI

/// Visual language for RAIF PLUS: deep ink, warm white text, one violet accent.
enum Theme {
    static let ink = Color(hex: 0x07070A)
    static let surface = Color(hex: 0x131419)
    static let surface2 = Color(hex: 0x1A1C22)
    static let line = Color.white.opacity(0.09)
    static let lineStrong = Color.white.opacity(0.18)

    static let text = Color(hex: 0xF3F1EC)
    static let dim = Color(hex: 0x96969F)
    static let dim2 = Color(hex: 0x6B6B75)

    static let accent = Color(hex: 0x9B87F5)
    static let ok = Color(hex: 0x4ADE80)
    static let warn = Color(hex: 0xF5A524)
    static let err = Color(hex: 0xF0616D)

    enum Radius {
        static let small: CGFloat = 10
        static let medium: CGFloat = 16
        static let large: CGFloat = 24
    }

    static let screenPad: CGFloat = 20

    /// Display type: heavy, tight, never all-caps.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .default)
    }

    /// Eyebrow labels: small, spaced, quiet.
    static let eyebrow = Font.system(size: 11, weight: .semibold)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

extension URL {
    /// Fails loudly at compile-time-authored literals instead of at playback time.
    init(checked string: String) {
        guard let url = URL(string: string) else {
            preconditionFailure("Invalid URL literal: \(string)")
        }
        self = url
    }
}

extension Double {
    /// `1:52:00` / `12:04`, matching the player design.
    var raifTimecode: String {
        guard isFinite, self >= 0 else { return "0:00" }
        let total = Int(self.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }
}
