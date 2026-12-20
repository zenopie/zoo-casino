import SwiftUI

/// Zoo Casino "Salon Privé" Design System.
///
/// Restrained dark luxury inspired by Monte Carlo private gaming salons,
/// brushed champagne brass, smoked emerald baccarat baize, and editorial
/// haute-horlogerie typography. Zero neon, zero clutter.
enum SalonTheme {
    // MARK: - Palette

    static let obsidian = Color(hex: 0x090A0C)
    static let obsidianSurface = Color(hex: 0x111317)
    static let obsidianElevated = Color(hex: 0x171A20)
    static let obsidianHairline = Color(hex: 0x262A33)

    static let baizeDeep = Color(hex: 0x0A1F19)
    static let baizeMid = Color(hex: 0x103027)
    static let baizeGlow = Color(hex: 0x174538)

    static let goldLight = Color(hex: 0xF2E2BA)
    static let gold = Color(hex: 0xD6B168)
    static let goldMuted = Color(hex: 0x9B7B3F)
    static let goldDim = Color(hex: 0x4E3E22)

    static let ivory = Color(hex: 0xF5F0E6)
    static let stone = Color(hex: 0xA69F93)
    static let ash = Color(hex: 0x67625A)

    static let oxblood = Color(hex: 0x6E1E29)
    static let oxbloodBright = Color(hex: 0xA63644)
    static let emeraldAccent = Color(hex: 0x3D9E7C)

    // MARK: - Gradients

    static let baizeGradient = LinearGradient(
        colors: [baizeMid, baizeDeep, Color(hex: 0x071511)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let goldMetallic = LinearGradient(
        colors: [goldLight, gold, goldMuted],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let goldRule = LinearGradient(
        colors: [goldDim.opacity(0.35), gold.opacity(0.65), goldDim.opacity(0.35)],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let obsidianBackdrop = LinearGradient(
        colors: [Color(hex: 0x0D0F13), obsidian, Color(hex: 0x060708)],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: - Typography

    static func displaySerif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func smallCaps(_ size: CGFloat = 11, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func tabular(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default).monospacedDigit()
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
