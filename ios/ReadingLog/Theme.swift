import SwiftUI
import UIKit

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255,
                  green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    init(hexString: String) {
        let clean = hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        self.init(hex: UInt32(clean, radix: 16) ?? 0x1e4d3b)
    }

    // Green and gold, in a light and a dark version.
    static let band = Color(light: 0x1e4d3b, dark: 0x10291f)      // deep forest green
    static let gold = Color(light: 0xd09a1e, dark: 0xe8bf4a)      // gold accent
    static let goldInk = Color(hex: 0x241900)                      // text on gold
    static let goldBright = Color(hex: 0xf6dc8a)                   // goal reached
    static let pageMint = Color(hex: 0x8fd9b6)                     // pages, next to gold for time
    static let bar = Color(light: 0x1e4d3b, dark: 0x6fcf97)       // progress bars and chart
    static let card = Color(light: 0xf2f6f1, dark: 0x142a20)
    static let appBG = Color(light: 0xffffff, dark: 0x0b1712)
    static let good = Color(light: 0x2f7d5b, dark: 0x6fcf97)
    static let mist = Color(hex: 0xcfe3d6)                         // soft text on green
}

enum Palette {
    static let covers = ["#1e4d3b", "#c9961c", "#2f7d5b", "#8a5a44", "#3d6b8c",
                         "#a8463d", "#5b4b8a", "#38384f", "#d17a22"]
}

extension Font {
    static func serif(_ style: Font.TextStyle, _ weight: Font.Weight = .bold) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

func fmtMinutes(_ m: Int) -> String {
    let h = m / 60, r = m % 60
    if h > 0 { return r > 0 ? "\(h)h \(r)m" : "\(h)h" }
    return "\(r)m"
}

func fmtGoalTime(_ m: Int) -> String {
    m < 600 ? fmtMinutes(m) : "\(Int((Double(m) / 60).rounded()))h"
}

func clockString(_ t: TimeInterval) -> String {
    let s = Int(t), h = s / 3600, m = (s % 3600) / 60, x = s % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, x) : String(format: "%d:%02d", m, x)
}

func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

/// Pill buttons used across the app.
struct PillStyle: ButtonStyle {
    enum Variant { case primary, onDark, soft, outline }
    var variant: Variant = .primary
    var small = false
    var fill = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(small ? .subheadline.weight(.semibold) : .body.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, small ? 12 : 20)
            .frame(maxWidth: fill ? .infinity : nil, minHeight: small ? 38 : 48)
            .foregroundStyle(foreground)
            .background(background, in: Capsule())
            .overlay(Capsule().strokeBorder(variant == .outline ? Color.secondary.opacity(0.3) : .clear, lineWidth: 1.5))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(Capsule())
    }

    private var foreground: Color {
        switch variant {
        case .primary: return .goldInk
        case .onDark: return .white
        case .soft, .outline: return .primary
        }
    }

    private var background: Color {
        switch variant {
        case .primary: return .gold
        case .onDark: return .white.opacity(0.14)
        case .soft: return .card
        case .outline: return .clear
        }
    }
}
