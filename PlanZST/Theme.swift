import SwiftUI

/// Kolory z projektu „Plan lekcji ZST Turek” (te same co w wersji Android).
enum PlanColors {
    static func header(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0x263450) : Color(hex: 0x34466B) }
    static func primary(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0x7FB2EE) : Color(hex: 0x286DC0) }
    static func background(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0x121720) : Color(hex: 0xF8F8F8) }
    static func ink(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0xEEEEEE) : Color(hex: 0x111111) }
    static func muted(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0xADB3BE) : Color(hex: 0x666666) }
    static func line(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0x38445A) : Color(hex: 0xDCDFE4) }
    static func tone(_ s: ColorScheme) -> Color { s == .dark ? Color(hex: 0x263D5C) : Color(hex: 0xD2E1F2) }

    /// Tło karty przedmiotu: hsl(h 85% 84%) jasny, hsl(h 55% 29%) ciemny.
    static func card(_ subject: String, _ s: ColorScheme) -> Color {
        s == .dark ? Color(hsl: subjectHue(subject), 0.55, 0.29) : Color(hsl: subjectHue(subject), 0.85, 0.84)
    }
    /// Pasek z lewej: hsl(h 75% 42%) jasny, hsl(h 85% 62%) ciemny.
    static func stripe(_ subject: String, _ s: ColorScheme) -> Color {
        s == .dark ? Color(hsl: subjectHue(subject), 0.85, 0.62) : Color(hsl: subjectHue(subject), 0.75, 0.42)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
    /// Kolor HSL (jak w CSS), przeliczony na HSB używany przez SwiftUI.
    init(hsl hue: Double, _ s: Double, _ l: Double) {
        let v = l + s * min(l, 1 - l)
        let sb = v == 0 ? 0 : 2 * (1 - l / v)
        self.init(hue: hue / 360, saturation: sb, brightness: v)
    }
}
