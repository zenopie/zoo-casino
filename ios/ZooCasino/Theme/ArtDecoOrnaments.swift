import SwiftUI

/// Fine-line Art Deco stepped corner frame evoking Monte Carlo brass inlay.
struct ArtDecoFrame: View {
    var cornerInset: CGFloat = 10
    var borderOpacity: Double = 0.55

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let c = min(cornerInset, min(w, h) * 0.12)

            ZStack {
                // Outer stepped hairline
                Path { p in
                    p.move(to: CGPoint(x: c, y: 0))
                    p.addLine(to: CGPoint(x: w - c, y: 0))
                    p.addLine(to: CGPoint(x: w - c, y: c * 0.45))
                    p.addLine(to: CGPoint(x: w - c * 0.45, y: c * 0.45))
                    p.addLine(to: CGPoint(x: w - c * 0.45, y: c))
                    p.addLine(to: CGPoint(x: w, y: c))
                    p.addLine(to: CGPoint(x: w, y: h - c))
                    p.addLine(to: CGPoint(x: w - c * 0.45, y: h - c))
                    p.addLine(to: CGPoint(x: w - c * 0.45, y: h - c * 0.45))
                    p.addLine(to: CGPoint(x: w - c, y: h - c * 0.45))
                    p.addLine(to: CGPoint(x: w - c, y: h))
                    p.addLine(to: CGPoint(x: c, y: h))
                    p.addLine(to: CGPoint(x: c, y: h - c * 0.45))
                    p.addLine(to: CGPoint(x: c * 0.45, y: h - c * 0.45))
                    p.addLine(to: CGPoint(x: c * 0.45, y: h - c))
                    p.addLine(to: CGPoint(x: 0, y: h - c))
                    p.addLine(to: CGPoint(x: 0, y: c))
                    p.addLine(to: CGPoint(x: c * 0.45, y: c))
                    p.addLine(to: CGPoint(x: c * 0.45, y: c * 0.45))
                    p.addLine(to: CGPoint(x: c, y: c * 0.45))
                    p.closeSubpath()
                }
                .stroke(SalonTheme.gold.opacity(borderOpacity), lineWidth: 0.8)

                // Subtle inner hairline
                RoundedRectangle(cornerRadius: 4)
                    .inset(by: 5)
                    .stroke(SalonTheme.gold.opacity(borderOpacity * 0.35), lineWidth: 0.5)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Hairline horizontal divider with a centered brass diamond.
struct SalonDivider: View {
    var body: some View {
        HStack(spacing: 10) {
            Rectangle()
                .fill(SalonTheme.goldRule)
                .frame(height: 0.6)
            Diamond()
                .fill(SalonTheme.gold.opacity(0.75))
                .frame(width: 5, height: 5)
            Rectangle()
                .fill(SalonTheme.goldRule)
                .frame(height: 0.6)
        }
    }
}

struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        p.closeSubpath()
        return p
    }
}

/// Prestige era grouping Zoo Casino's 50 escalating collector badges.
enum ZooBadgeEra: Int, CaseIterable, Identifiable {
    case menagerie = 1   // Tiers 1 - 10 (Sovereign & Menagerie)
    case gemstone = 2    // Tiers 11 - 20 (Silver & Gemstone)
    case goldGuild = 3   // Tiers 21 - 30 (18K & 24K Gold Guild)
    case imperial = 4    // Tiers 31 - 40 (Imperial Starburst)
    case apexPrism = 5   // Tiers 41 - 50 (Apex Crown & Prism)

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .menagerie: "I · SOVEREIGN & MENAGERIE"
        case .gemstone: "II · SILVER & GEMSTONE"
        case .goldGuild: "III · GOLD GUILD"
        case .imperial: "IV · IMPERIAL STARBURST"
        case .apexPrism: "V · APEX PRISM"
        }
    }

    var tierRange: ClosedRange<Int> {
        let start = (rawValue - 1) * 10 + 1
        return start ... (start + 9)
    }

    var subtitle: String {
        switch self {
        case .menagerie: "FREE – 9 ANML"
        case .gemstone: "10 – 19 ANML"
        case .goldGuild: "20 – 29 ANML"
        case .imperial: "30 – 39 ANML"
        case .apexPrism: "40 – 49 ANML"
        }
    }
}

/// Visual specification for Zoo Casino's 50 escalating real-animal badges (starting with Tier 1: Sovereign).
struct ZooBadgeSpec {
    static let totalBadges: Int = 50

    let tier: Int
    let name: String
    let metalLabel: String
    let roman: String
    let era: ZooBadgeEra
    let rimColors: [Color]
    let coreColors: [Color]
    let accentColor: Color
    let glowColor: Color
    let symbol: String
    let hasSunburst: Bool
    let hasStarburst: Bool
    let hasDoubleStarburst: Bool
    let hasJewelPips: Bool
    let hasCrownPip: Bool

    static func forTier(_ tier: Int) -> ZooBadgeSpec {
        let t = max(1, min(totalBadges, tier))
        let era = ZooBadgeEra(rawValue: ((t - 1) / 10) + 1) ?? .apexPrism
        let roman = romanNumeral(for: t)

        // (name, metalLabel, symbol, rimHexes, coreHexes, accentHex, glowHex)
        let entry: (String, String, String, [UInt32], [UInt32], UInt32, UInt32) = {
            switch t {
            // ERA I: SOVEREIGN & MENAGERIE (1 - 10 · FREE to 9 ANML)
            case 1:  return ("Sovereign",   "EMERALD SLATE",     "crown.fill",         [0x62C39F, 0x3D9E7C, 0x1E5E48], [0x122620, 0x0A1612], 0x6EE0B8, 0x3D9E7C)
            case 2:  return ("Hare",        "BRUSHED COPPER",    "hare.fill",          [0xE6AD8B, 0xB86F48, 0x6E3B21], [0x22140E, 0x120A07], 0xF2BEA0, 0xB86F48)
            case 3:  return ("Tortoise",    "ANTIQUE BRONZE",    "tortoise.fill",      [0xE4BE8A, 0xAF8248, 0x694820], [0x22190E, 0x120D07], 0xF0CFA0, 0xAF8248)
            case 4:  return ("Fox",         "RUSSET IRON",       "pawprint.fill",      [0xDE9C7A, 0xA85B3C, 0x5E2E1C], [0x24120C, 0x130906], 0xEEB496, 0xA85B3C)
            case 5:  return ("Viper",       "SMOKED PEWTER",     "bolt.fill",          [0xC2CDD6, 0x7E8D9B, 0x45505C], [0x161B21, 0x0B0E12], 0xD4DEE8, 0x7E8D9B)
            case 6:  return ("Badger",      "FORGED STEEL",      "shield.fill",        [0xCFD8E3, 0x8A99AB, 0x4E5B6B], [0x181E26, 0x0C1015], 0xDFE7F2, 0x8A99AB)
            case 7:  return ("Wild Boar",   "DUSK BRASS",        "moon.fill",          [0xE5CA8E, 0xB89652, 0x6E5524], [0x221C10, 0x120E08], 0xF2DBAA, 0xB89652)
            case 8:  return ("Ocelot",      "OLIVE BRASS",       "eye.fill",           [0xC9D192, 0x8B964E, 0x4E5626], [0x1B1F10, 0x0E1008], 0xDCE3A8, 0x8B964E)
            case 9:  return ("Jackal",      "OBSIDIAN COPPER",   "flame.fill",         [0xE6A182, 0xB55F3F, 0x692E1C], [0x26120D, 0x140806], 0xF4B79B, 0xC46A47)
            case 10: return ("Bighorn Ram", "BURNISHED BRONZE",  "sparkles",           [0xF2CD98, 0xCA8E4B, 0x7A4F22], [0x291B0E, 0x140D07], 0xFAE0B8, 0xCA8E4B)

            // ERA II: SILVER & GEMSTONE (11 - 20 · 10 to 19 ANML)
            case 11: return ("Stag",        "SILVER SAPPHIRE",   "leaf.fill",          [0xE8F1FF, 0x7DA8E3, 0x355A94], [0x112445, 0x081224], 0xC8DFFF, 0x4E86DB)
            case 12: return ("Wolf",        "PLATINUM MOON",     "moon.stars.fill",    [0xF0F5FC, 0xA6B8D1, 0x566985], [0x172030, 0x0B101A], 0xE2ECFA, 0x89A6CF)
            case 13: return ("Hawk",        "STERLING COBALT",   "bird.fill",          [0xE2EEFF, 0x5B93E8, 0x264D8F], [0x0E224A, 0x071226], 0xBED9FF, 0x3E7FE0)
            case 14: return ("Owl",         "SILVER JADE",       "eye.fill",           [0xD8FFF2, 0x4CC9A4, 0x1C785E], [0x0D332B, 0x071C17], 0xAEFFE4, 0x3AD1A4)
            case 15: return ("Cobra",       "CHROME TOPAZ",      "bolt.fill",          [0xFFF0CC, 0xD9A84E, 0x825E1F], [0x2B200B, 0x161005], 0xFFE3A3, 0xD9A84E)
            case 16: return ("Puma",        "SILVER GARNET",     "pawprint.fill",      [0xFFD9DE, 0xC95F73, 0x732436], [0x331018, 0x19070C], 0xFFB8C4, 0xC95068)
            case 17: return ("Wolverine",   "PLATINUM PERIDOT",  "shield.lefthalf.filled", [0xE6FFCC, 0x88C952, 0x447521], [0x1A2E0E, 0x0D1707], 0xCEFFA3, 0x7BC443)
            case 18: return ("Falcon",      "AQUAMARINE SILVER", "wind",               [0xD9FAFF, 0x55C0D6, 0x1F6C82], [0x0D2C36, 0x06161C], 0xB3F2FF, 0x45B9D1)
            case 19: return ("Panther",     "SILVER AMETHYST",   "pawprint.fill",      [0xF0E0FF, 0xA272D9, 0x522D82], [0x24123D, 0x11081F], 0xDFC4FF, 0x9963D6)
            case 20: return ("Ibex",        "PLATINUM CITRINE",  "star.fill",          [0xFFF6CC, 0xE6BD53, 0x8C6B1D], [0x2E240B, 0x171205], 0xFFECA3, 0xE6B945)

            // ERA III: GOLD GUILD (21 - 30 · 20 to 29 ANML)
            case 21: return ("Cheetah",     "18K AMBER GOLD",    "bolt.circle.fill",   [0xFFEBB8, 0xE39F3B, 0x8F5814], [0x331E09, 0x1A0F04], 0xFFDC8A, 0xE69A32)
            case 22: return ("Jaguar",      "18K EMERALD GOLD",  "pawprint.fill",      [0xF7F2C6, 0xCBB255, 0x3A8A6A], [0x11362A, 0x081C15], 0xF5ECAD, 0x52B88D)
            case 23: return ("Condor",      "18K ROSE GOLD",     "bird.fill",          [0xFFE2D4, 0xDB8E72, 0x874534], [0x331712, 0x1A0B08], 0xFFCDB8, 0xDB8467)
            case 24: return ("Bison",       "18K CRIMSON GOLD",  "shield.fill",        [0xFFE4C4, 0xD97B48, 0x822626], [0x381212, 0x1C0808], 0xFFCFA3, 0xD45242)
            case 25: return ("Manta",       "20K OCEAN GOLD",    "water.waves",        [0xF5F0C6, 0x5BBAD4, 0x26658A], [0x0D283B, 0x06141F], 0xCCF2FF, 0x45AED1)
            case 26: return ("Shark",       "20K STEEL GOLD",    "fish.fill",          [0xFFF2CC, 0x9EB4CC, 0x435A73], [0x142233, 0x0A111A], 0xE6F0FA, 0x84A2C2)
            case 27: return ("Sea Turtle",  "22K JADE GOLD",     "leaf.fill",          [0xF7F5C1, 0x62C78E, 0x22734B], [0x0F3623, 0x071C12], 0xCCF7DE, 0x4AC280)
            case 28: return ("Tiger",       "22K SOLAR GOLD",    "flame.fill",         [0xFFF0BA, 0xEB9B2F, 0x994D11], [0x3B1D08, 0x1E0D03], 0xFFDF85, 0xEB9226)
            case 29: return ("Grizzly",     "24K BRONZE GOLD",   "pawprint.fill",      [0xFFF2C9, 0xDBA24A, 0x8A5618], [0x331F0B, 0x1A0F05], 0xFFE29E, 0xDBA042)
            case 30: return ("Lion",        "24K CHAMPAGNE GOLD","crown.fill",         [0xFFF6D6, 0xE8BE5A, 0x966C1E], [0x174234, 0x091F18], 0xFFEFB0, 0xE8BE5A)

            // ERA IV: IMPERIAL STARBURST (31 - 40 · 30 to 39 ANML)
            case 31: return ("Golden Eagle","IMPERIAL RUBY",     "bird.fill",          [0xFFE0CC, 0xE68867, 0x8F2D33], [0x541120, 0x26060D], 0xFFD2B8, 0xD6364E)
            case 32: return ("Moose",       "ROSE GOLD GARNET",  "pawprint.fill",      [0xFFDBD6, 0xDE7A7A, 0x85293A], [0x4D1120, 0x24060E], 0xFFC4C4, 0xD1435B)
            case 33: return ("Scorpion",    "VENETIAN EMERALD",  "bolt.fill",          [0xE6FFED, 0x4BD696, 0x17704B], [0x0D3D2A, 0x061E14], 0xB8FFD6, 0x3AD68F)
            case 34: return ("Snow Leopard","GLACIER PLATINUM",  "snowflake",          [0xFFFFFF, 0xA8DCFF, 0x447BB0], [0x112B47, 0x081524], 0xDFF2FF, 0x6BB9FF)
            case 35: return ("Buffalo",     "OBSIDIAN GOLD",     "bolt.shield.fill",   [0xFFF2C2, 0xD9A938, 0x4A3A16], [0x1C1810, 0x0A0906], 0xFFE699, 0xE0B03B)
            case 36: return ("Walrus",      "MOLTEN AMBER",      "flame.fill",         [0xFFEDBA, 0xF08B2E, 0x993514], [0x451708, 0x210A03], 0xFFD68A, 0xF07824)
            case 37: return ("Polar Bear",  "ARCTIC DIAMOND",    "star.fill",          [0xFFFFFF, 0xC9E6FF, 0x6B95BD], [0x182C42, 0x0B1624], 0xF0F8FF, 0x99D1FF)
            case 38: return ("Silverback",  "SOLAR SCARLET",     "sun.max.fill",       [0xFFF2B8, 0xFF8C3B, 0xB82925], [0x4A1809, 0x210904], 0xFFE29E, 0xFF6B2B)
            case 39: return ("Rhino",       "TITANIUM GOLD",     "shield.fill",        [0xFFF7E0, 0xC9B99B, 0x6E6454], [0x26231E, 0x12100E], 0xFFF0CC, 0xD4C09B)
            case 40: return ("Hippo",       "ROYAL AMETHYST",    "seal.fill",          [0xF4E6FF, 0xB378F0, 0x5A2A99], [0x2E1352, 0x150826], 0xE6CCFF, 0xA563F0)

            // ERA V: APEX CROWN & PRISM (41 - 50 · 40 to 49 ANML)
            case 41: return ("Elephant",    "IVORY 24K GOLD",    "crown.fill",         [0xFFFFFF, 0xF5D98E, 0xB3832D, 0xFFECC2], [0x262116, 0x120F09], 0xFFF7DB, 0xF2C96B)
            case 42: return ("Great White", "ABYSSAL SAPPHIRE",  "fish.fill",          [0xFFFFFF, 0x70C6FF, 0x2F6BD9, 0xA8F0FF], [0x0D244D, 0x061126], 0xD9F4FF, 0x4EA6FF)
            case 43: return ("Sperm Whale", "OCEAN PLATINUM",    "water.waves",        [0xFFFFFF, 0x8CE3E8, 0x3B7CB8, 0xE0F7FF], [0x0D2E3D, 0x06161F], 0xDDFBFF, 0x62D1E0)
            case 44: return ("Octopus",     "AURORA OPAL",       "sparkles",           [0xFFFFFF, 0x7CF5D0, 0x9980FF, 0xFFE3A3], [0x17293D, 0x0B1421], 0xE8FFF8, 0x7AF0CF)
            case 45: return ("Giant Squid", "MIDNIGHT VIOLET",   "star.circle.fill",   [0xFFE8FF, 0xC875FF, 0x6724B8, 0x7CE6FF], [0x2C0F4D, 0x130624], 0xF2D4FF, 0xBA5CFF)
            case 46: return ("Albatross",   "CELESTIAL SILVER",  "bird.fill",          [0xFFFFFF, 0xD4E8FF, 0x8CA6D9, 0xFFF3C9], [0x182540, 0x0B1221], 0xF2F7FF, 0xB5D2FF)
            case 47: return ("Harpy Eagle", "CRIMSON PRISM",     "sun.max.fill",       [0xFFFFFF, 0xFF9966, 0xD62E4C, 0xFFE699], [0x4D0E1E, 0x24060D], 0xFFE6CC, 0xFF5266)
            case 48: return ("Mammoth",     "MOLTEN DIAMOND",    "flame.fill",         [0xFFFFFF, 0xFFD966, 0xFF7729, 0xFFF4CC], [0x451D06, 0x210C02], 0xFFF0B8, 0xFF9D2E)
            case 49: return ("Orca",        "AMETHYST PRISM",    "sparkles",           [0xFFFFFF, 0xC494FF, 0x6332D6, 0x7AE8D2], [0x24104A, 0x0E0624], 0xEFE0FF, 0xB073FF)
            default: return ("Blue Whale",  "APEX PRISM",        "diamond.fill",       [0xFFFFFF, 0xF7DF99, 0x72E8C8, 0xB68CFF], [0x261B47, 0x0B1E21], 0xFFFDF2, 0xF0D27A)
            }
        }()

        return ZooBadgeSpec(
            tier: t,
            name: entry.0,
            metalLabel: entry.1,
            roman: roman,
            era: era,
            rimColors: entry.3.map { Color(hex: $0) },
            coreColors: entry.4.map { Color(hex: $0) },
            accentColor: Color(hex: entry.5),
            glowColor: Color(hex: entry.6).opacity(era == .apexPrism ? 0.65 : (era == .imperial ? 0.54 : (era == .goldGuild ? 0.46 : 0.36))),
            symbol: entry.2,
            hasSunburst: t >= 11,
            hasStarburst: t >= 31,
            hasDoubleStarburst: t >= 41,
            hasJewelPips: t >= 21,
            hasCrownPip: t >= 31
        )
    }

    static func romanNumeral(for n: Int) -> String {
        let numerals: [(Int, String)] = [
            (50, "L"), (40, "XL"), (10, "X"), (9, "IX"),
            (5, "V"), (4, "IV"), (1, "I"),
        ]
        var remaining = max(1, n)
        var out = ""
        for (value, symbol) in numerals {
            while remaining >= value {
                out += symbol
                remaining -= value
            }
        }
        return out
    }
}

/// Escalating luxury collector badge representing Zoo Casino's 50 ticket tiers.
/// Scales cleanly from compact 28pt plaques up to 96pt Vault showcase medallions.
struct MenagerieCrest: View {
    let tier: Int
    var size: CGFloat = 28
    var unlocked: Bool = true

    private var spec: ZooBadgeSpec { ZooBadgeSpec.forTier(tier) }

    var body: some View {
        let rimGradient = LinearGradient(
            colors: unlocked ? spec.rimColors : [SalonTheme.obsidianHairline, SalonTheme.ash.opacity(0.45)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        let coreGradient = RadialGradient(
            colors: unlocked ? spec.coreColors : [SalonTheme.obsidianElevated, SalonTheme.obsidian],
            center: .center,
            startRadius: 1,
            endRadius: size * 0.55
        )
        let medalSize = spec.hasDoubleStarburst ? size * 0.78 : (spec.hasStarburst ? size * 0.82 : size * 0.94)

        ZStack {
            // Soft outer aura (scales up across eras)
            if unlocked && tier >= 7 {
                Circle()
                    .fill(spec.glowColor)
                    .frame(width: size * (spec.hasDoubleStarburst ? 1.12 : 1.04), height: size * (spec.hasDoubleStarburst ? 1.12 : 1.04))
                    .blur(radius: size * (spec.hasDoubleStarburst ? 0.26 : (spec.hasStarburst ? 0.22 : 0.15)))
            }

            // Era V (Tiers 41 - 50): Secondary counter-rotated imperial starburst halo
            if spec.hasDoubleStarburst {
                let outerPts = tier >= 48 ? 16 : 12
                StarburstBadgeShape(points: outerPts, innerRatio: 0.74)
                    .fill(rimGradient.opacity(unlocked ? 0.24 : 0.08))
                    .frame(width: size * 1.04, height: size * 1.04)
                    .rotationEffect(.degrees(180.0 / Double(outerPts)))
                StarburstBadgeShape(points: outerPts, innerRatio: 0.74)
                    .stroke(rimGradient.opacity(unlocked ? 0.65 : 0.2), lineWidth: max(0.6, size * 0.018))
                    .frame(width: size * 1.04, height: size * 1.04)
                    .rotationEffect(.degrees(180.0 / Double(outerPts)))
            }

            // Era IV & V (Tiers 31 - 50): Ornate starburst halo behind the medallion
            if spec.hasStarburst {
                let pts = tier >= 46 ? 12 : (tier >= 36 ? 10 : 8)
                StarburstBadgeShape(points: pts, innerRatio: spec.hasDoubleStarburst ? 0.72 : 0.76)
                    .fill(rimGradient.opacity(unlocked ? 0.36 : 0.14))
                    .frame(width: size, height: size)
                StarburstBadgeShape(points: pts, innerRatio: spec.hasDoubleStarburst ? 0.72 : 0.76)
                    .stroke(rimGradient.opacity(unlocked ? 0.94 : 0.3), lineWidth: max(0.7, size * 0.024))
                    .frame(width: size, height: size)
            }

            // Main faceted badge body
            OctagonShape()
                .fill(coreGradient)
                .frame(width: medalSize, height: medalSize)

            // Era II+ (Tiers 11 - 50): Engraved radial sunburst rays inside the enamel
            if spec.hasSunburst && unlocked {
                SunburstRaysShape(rays: tier >= 21 ? 16 : 12)
                    .stroke(spec.accentColor.opacity(tier >= 31 ? 0.28 : 0.18), lineWidth: max(0.5, size * 0.014))
                    .frame(width: medalSize * 0.84, height: medalSize * 0.84)
                    .clipShape(OctagonShape())
            }

            // Outer metallic bezel
            OctagonShape()
                .stroke(rimGradient, lineWidth: max(1.1, size * (tier >= 21 ? 0.056 : 0.042)))
                .frame(width: medalSize, height: medalSize)

            // Inner hairline inlay
            OctagonShape()
                .inset(by: max(2.2, medalSize * 0.1))
                .stroke(rimGradient.opacity(unlocked ? 0.55 : 0.22), lineWidth: max(0.5, size * 0.018))
                .frame(width: medalSize, height: medalSize)

            // Era V inner diamond ring
            if spec.hasDoubleStarburst && unlocked && size >= 44 {
                Circle()
                    .stroke(spec.accentColor.opacity(0.32), style: StrokeStyle(lineWidth: max(0.6, size * 0.014), dash: [2, 3]))
                    .frame(width: medalSize * 0.68, height: medalSize * 0.68)
            }

            // Bezel studs & jewel pips (2 -> 4 -> 8)
            if unlocked && tier >= 3 && size >= 34 {
                let pipCount = spec.hasJewelPips ? 8 : (tier >= 7 ? 4 : 2)
                ForEach(0 ..< pipCount, id: \.self) { idx in
                    let angle = (Double(idx) / Double(pipCount)) * 2.0 * .pi - .pi / 2.0
                    let radius = medalSize * 0.435
                    Diamond()
                        .fill(spec.accentColor)
                        .frame(width: max(2.3, size * 0.062), height: max(2.3, size * 0.062))
                        .offset(
                            x: CGFloat(cos(angle)) * radius,
                            y: CGFloat(sin(angle)) * radius
                        )
                }
            }

            // Center emblem (Tier 1 Sovereign uses crown.fill; Tiers 2-50 use PhyloPic natural silhouettes)
            let silhouetteName = String(format: "badge_animal_%02d", spec.tier)
            let useSilhouette = spec.tier >= 2
            let iconGradient = unlocked
                ? LinearGradient(
                    colors: [Color.white.opacity(0.96), spec.accentColor],
                    startPoint: .top,
                    endPoint: .bottom
                )
                : LinearGradient(
                    colors: [SalonTheme.ash.opacity(0.65), SalonTheme.ash.opacity(0.35)],
                    startPoint: .top,
                    endPoint: .bottom
                )

            VStack(spacing: size * 0.015) {
                if spec.hasCrownPip && size >= 44 {
                    Image(systemName: "crown.fill")
                        .font(.system(size: size * 0.115, weight: .bold))
                        .foregroundStyle(unlocked ? spec.accentColor : SalonTheme.ash)
                }
                if useSilhouette {
                    let s = medalSize * (spec.hasCrownPip && size >= 44 ? 0.50 : 0.56)
                    Image(silhouetteName)
                        .renderingMode(.template)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: s, height: s)
                        .foregroundStyle(iconGradient)
                        .shadow(color: unlocked ? spec.glowColor : .clear, radius: size * 0.08)
                } else {
                    Image(systemName: spec.symbol)
                        .font(.system(size: medalSize * 0.4, weight: .semibold))
                        .foregroundStyle(iconGradient)
                        .shadow(color: unlocked ? spec.glowColor : .clear, radius: size * 0.08)
                }
            }

            // Tier cartouche pip at bottom rim when medium/large
            if size >= 46 {
                Text(spec.roman)
                    .font(SalonTheme.displaySerif(max(7.5, size * 0.13), weight: .bold))
                    .foregroundStyle(unlocked ? SalonTheme.obsidian : SalonTheme.stone)
                    .padding(.horizontal, max(5, size * 0.09))
                    .padding(.vertical, max(1.5, size * 0.024))
                    .background(
                        Capsule()
                            .fill(unlocked ? rimGradient : LinearGradient(colors: [SalonTheme.obsidianSurface], startPoint: .top, endPoint: .bottom))
                    )
                    .overlay(
                        Capsule()
                            .stroke(SalonTheme.obsidian.opacity(0.65), lineWidth: 0.7)
                    )
                    .offset(y: medalSize * 0.46)
            }
        }
        .frame(width: size, height: size)
        .opacity(unlocked ? 1.0 : 0.58)
    }
}

struct StarburstBadgeShape: Shape {
    let points: Int
    let innerRatio: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerR = min(rect.width, rect.height) * 0.5
        let innerR = outerR * innerRatio
        let total = max(6, points) * 2
        var path = Path()
        for i in 0 ..< total {
            let angle = (Double(i) / Double(total)) * 2.0 * .pi - .pi / 2.0
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(
                x: center.x + CGFloat(cos(angle)) * r,
                y: center.y + CGFloat(sin(angle)) * r
            )
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()
        return path
    }
}

struct SunburstRaysShape: Shape {
    let rays: Int

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) * 0.5
        var path = Path()
        for i in 0 ..< max(4, rays) {
            let angle = (Double(i) / Double(rays)) * 2.0 * .pi
            path.move(to: center)
            path.addLine(to: CGPoint(
                x: center.x + CGFloat(cos(angle)) * r,
                y: center.y + CGFloat(sin(angle)) * r
            ))
        }
        return path
    }
}

struct OctagonShape: InsettableShape {
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let cut = min(r.width, r.height) * 0.28
        var p = Path()
        p.move(to: CGPoint(x: r.minX + cut, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - cut, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + cut))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - cut))
        p.addLine(to: CGPoint(x: r.maxX - cut, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + cut, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - cut))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + cut))
        p.closeSubpath()
        return p
    }
}

/// Subtle woven baize felt grid overlay for the hero jackpot card.
struct BaizeWeaveOverlay: View {
    var body: some View {
        Canvas { ctx, size in
            let step: CGFloat = 14
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                path.move(to: CGPoint(x: x + size.height, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
                x += step
            }
            ctx.stroke(path, with: .color(SalonTheme.gold.opacity(0.035)), lineWidth: 0.5)
        }
        .allowsHitTesting(false)
    }
}

/// Tactile champagne-gold primary call-to-action button.
struct SalonGoldButton: View {
    let title: String
    var subtitle: String? = nil
    var busy: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            let gen = UIImpactFeedbackGenerator(style: .medium)
            gen.impactOccurred()
            action()
        } label: {
            VStack(spacing: 2) {
                if busy {
                    ProgressView()
                        .tint(SalonTheme.obsidian)
                } else {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(SalonTheme.obsidian)
                    if let subtitle {
                        Text(subtitle)
                            .font(SalonTheme.tabular(11, weight: .medium))
                            .foregroundStyle(SalonTheme.obsidian.opacity(0.75))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 54)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(SalonTheme.goldMetallic)
                    .opacity(disabled ? 0.35 : 1.0)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(SalonTheme.goldLight.opacity(0.55), lineWidth: 0.6)
            )
            .shadow(color: SalonTheme.gold.opacity(disabled ? 0 : 0.18), radius: 14, y: 6)
        }
        .disabled(disabled || busy)
        .buttonStyle(.plain)
    }
}

/// Secondary obsidian hairline button.
struct SalonOutlineButton: View {
    let title: String
    var icon: String? = nil
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .medium))
                }
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .tracking(0.4)
            }
            .foregroundStyle(SalonTheme.goldLight)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SalonTheme.obsidianElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(SalonTheme.gold.opacity(0.35), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}
