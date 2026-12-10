import SwiftUI
import UIKit

/// Colours of the whole app. They follow the theme chosen in "Pamja" (Studio / OLED / Neon / Brendi).
enum Theme {
    static var style: DeckTheme { Appearance.theme }

    static var background: Color {
        switch style {
        case .studio, .brand: return Color(red: 0.050, green: 0.053, blue: 0.062)
        case .glass: return Color(red: 0.045, green: 0.05, blue: 0.075)
        case .oled: return Color.black
        case .neon: return Color(red: 0.025, green: 0.022, blue: 0.055)
        }
    }
    static var panel: Color {
        switch style {
        case .studio, .brand: return Color(red: 0.078, green: 0.082, blue: 0.094).opacity(0.92)
        case .glass: return Color.white.opacity(0.06)
        case .oled: return Color(red: 0.03, green: 0.03, blue: 0.035).opacity(0.94)
        case .neon: return Color(red: 0.045, green: 0.04, blue: 0.09).opacity(0.9)
        }
    }
    static var raised: Color {
        switch style {
        case .studio, .brand: return Color(red: 0.135, green: 0.14, blue: 0.158)
        case .glass: return Color.white.opacity(0.10)
        case .oled: return Color(red: 0.09, green: 0.09, blue: 0.10)
        case .neon: return Color(red: 0.10, green: 0.09, blue: 0.18)
        }
    }
    static var stroke: Color { style == .neon ? accent.opacity(0.25) : Color.white.opacity(style == .glass ? 0.14 : 0.07) }
    static let textDim = Color.white.opacity(0.55)
    static var accent: Color {
        switch style {
        case .studio, .oled: return Color(red: 0.32, green: 0.55, blue: 1.0)
        case .glass: return Color(red: 0.45, green: 0.7, blue: 1.0)
        case .neon: return Color(red: 0.0, green: 0.88, blue: 1.0)
        case .brand: return Color(hex: Appearance.brandHex, fallback: Color(red: 0.32, green: 0.55, blue: 1.0))
        }
    }
    static let ok = Color(red: 0.2, green: 0.8, blue: 0.45)
    static let bad = Color(red: 0.95, green: 0.33, blue: 0.33)
    static let defaultButton = Color(red: 0.25, green: 0.27, blue: 0.31)
}

extension Color {
    /// "#RRGGBB" → Color, or `fallback` when missing/invalid.
    init(hex: String?, fallback: Color) {
        guard var s = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            self = fallback
            return
        }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else {
            self = fallback
            return
        }
        self = Color(red: Double((v >> 16) & 0xFF) / 255.0,
                     green: Double((v >> 8) & 0xFF) / 255.0,
                     blue: Double(v & 0xFF) / 255.0)
    }
}

/// Only shows SF Symbols that exist on this iPadOS version.
enum Symbols {
    private static var cache: [String: Bool] = [:]

    static func valid(_ name: String?) -> String? {
        guard let name = name, !name.isEmpty else { return nil }
        if let known = cache[name] { return known ? name : nil }
        let ok = UIImage(systemName: name) != nil
        cache[name] = ok
        return ok ? name : nil
    }
}
