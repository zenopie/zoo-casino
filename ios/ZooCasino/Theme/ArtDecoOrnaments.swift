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

/// Visual specification for Zoo Casino's escalating collector badges.
struct ZooBadgeSpec {
    let tier: Int
    let name: String
    let metalLabel: String
    let roman: String
    let rimColors: [Color]
    let coreColors: [Color]
    let accentColor: Color
    let glowColor: Color
    let symbol: String
    let hasSunburst: Bool
    let hasStarburst: Bool
    let hasJewelPips: Bool
    let hasCrownPip: Bool

    static func forTier(_ tier: Int) -> ZooBadgeSpec {
        let clamped = max(1, tier)
        switch clamped {
        case 1:
            // Tier I — Panther: Brushed Slate & Deep Emerald
            return ZooBadgeSpec(
                tier: 1,
                name: "Panther",
                metalLabel: "EMERALD SLATE",
                roman: "I",
                rimColors: [Color(hex: 0x62C39F), Color(hex: 0x3D9E7C), Color(hex: 0x1E5E48)],
                coreColors: [Color(hex: 0x122620), Color(hex: 0x0A1612)],
                accentColor: Color(hex: 0x6EE0B8),
                glowColor: Color(hex: 0x3D9E7C).opacity(0.28),
                symbol: "pawprint.fill",
                hasSunburst: false,
                hasStarburst: false,
                hasJewelPips: false,
                hasCrownPip: false
            )
        case 2:
            // Tier II — Stag: Burnished Bronze & Antique Copper
            return ZooBadgeSpec(
                tier: 2,
                name: "Stag",
                metalLabel: "BURNISHED BRONZE",
                roman: "II",
                rimColors: [Color(hex: 0xE7B88E), Color(hex: 0xC48453), Color(hex: 0x7A4B2A)],
                coreColors: [Color(hex: 0x241710), Color(hex: 0x130B08)],
                accentColor: Color(hex: 0xF0C7A0),
                glowColor: Color(hex: 0xC48453).opacity(0.32),
                symbol: "shield.fill",
                hasSunburst: false,
                hasStarburst: false,
                hasJewelPips: false,
                hasCrownPip: false
            )
        case 3:
            // Tier III — Falcon: Sterling Platinum & Midnight Sapphire
            return ZooBadgeSpec(
                tier: 3,
                name: "Falcon",
                metalLabel: "STERLING SAPPHIRE",
                roman: "III",
                rimColors: [Color(hex: 0xEEF4FF), Color(hex: 0xA8BBD6), Color(hex: 0x5B6E8A)],
                coreColors: [Color(hex: 0x152542), Color(hex: 0x0B1426)],
                accentColor: Color(hex: 0xDCE9FF),
                glowColor: Color(hex: 0x5C8CE6).opacity(0.38),
                symbol: "bird.fill",
                hasSunburst: true,
                hasStarburst: false,
                hasJewelPips: false,
                hasCrownPip: false
            )
        case 4:
            // Tier IV — Lion: 24K Champagne Gold & Royal Emerald
            return ZooBadgeSpec(
                tier: 4,
                name: "Lion",
                metalLabel: "24K CHAMPAGNE GOLD",
                roman: "IV",
                rimColors: [Color(hex: 0xFFF3CC), Color(hex: 0xDFB65E), Color(hex: 0x8F6824)],
                coreColors: [Color(hex: 0x173D31), Color(hex: 0x0A1F19)],
                accentColor: Color(hex: 0xFFE9A8),
                glowColor: Color(hex: 0xDFB65E).opacity(0.45),
                symbol: "crown.fill",
                hasSunburst: true,
                hasStarburst: false,
                hasJewelPips: true,
                hasCrownPip: false
            )
        case 5:
            // Tier V — Griffin: Rose Gold & Imperial Ruby
            return ZooBadgeSpec(
                tier: 5,
                name: "Griffin",
                metalLabel: "IMPERIAL RUBY",
                roman: "V",
                rimColors: [Color(hex: 0xFFD9C2), Color(hex: 0xE28E6E), Color(hex: 0x8C3D34)],
                coreColors: [Color(hex: 0x4D131E), Color(hex: 0x22070D)],
                accentColor: Color(hex: 0xFFCFB3),
                glowColor: Color(hex: 0xC9384D).opacity(0.5),
                symbol: "flame.fill",
                hasSunburst: true,
                hasStarburst: true,
                hasJewelPips: true,
                hasCrownPip: true
            )
        case 6:
            // Tier VI — Sovereign: Diamond Prism, 24K Gold & Royal Amethyst
            return ZooBadgeSpec(
                tier: 6,
                name: "Sovereign",
                metalLabel: "SOVEREIGN PRISM",
                roman: "VI",
                rimColors: [Color(hex: 0xFFFFFF), Color(hex: 0xF4DC9B), Color(hex: 0x9C75E0), Color(hex: 0x5CE0B8)],
                coreColors: [Color(hex: 0x271946), Color(hex: 0x0D1B22)],
                accentColor: Color(hex: 0xFFF8E1),
                glowColor: Color(hex: 0xB38BFF).opacity(0.55),
                symbol: "diamond.fill",
                hasSunburst: true,
                hasStarburst: true,
                hasJewelPips: true,
                hasCrownPip: true
            )
        default:
            // Tier VII+ — Imperial: Celestial Diamond & Crown
            return ZooBadgeSpec(
                tier: clamped,
                name: "Imperial \(clamped)",
                metalLabel: "CELESTIAL IMPERIAL",
                roman: Self.romanNumeral(for: clamped),
                rimColors: [Color(hex: 0xFFFFFF), Color(hex: 0xFFE699), Color(hex: 0x7AE8D2), Color(hex: 0xC69EFF)],
                coreColors: [Color(hex: 0x1E1638), Color(hex: 0x09161D)],
                accentColor: Color(hex: 0xFFFFFF),
                glowColor: Color(hex: 0xF2D48A).opacity(0.65),
                symbol: "sparkles",
                hasSunburst: true,
                hasStarburst: true,
                hasJewelPips: true,
                hasCrownPip: true
            )
        }
    }

    static func romanNumeral(for n: Int) -> String {
        switch n {
        case 1: "I"
        case 2: "II"
        case 3: "III"
        case 4: "IV"
        case 5: "V"
        case 6: "VI"
        case 7: "VII"
        case 8: "VIII"
        case 9: "IX"
        case 10: "X"
        case 11: "XI"
        case 12: "XII"
        default: "\(n)"
        }
    }
}

/// Escalating luxury collector badge representing Zoo Casino's ticket tiers.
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
        let medalSize = spec.hasStarburst ? size * 0.82 : size * 0.94

        ZStack {
            // Soft outer aura for higher unlocked tiers
            if unlocked && tier >= 3 {
                Circle()
                    .fill(spec.glowColor)
                    .frame(width: size * 1.05, height: size * 1.05)
                    .blur(radius: size * (tier >= 5 ? 0.22 : 0.16))
            }

            // Tier V+: Ornate outer starburst halo behind the medallion
            if spec.hasStarburst {
                StarburstBadgeShape(points: tier >= 6 ? 12 : 8, innerRatio: 0.76)
                    .fill(rimGradient.opacity(unlocked ? 0.35 : 0.14))
                    .frame(width: size, height: size)
                StarburstBadgeShape(points: tier >= 6 ? 12 : 8, innerRatio: 0.76)
                    .stroke(rimGradient.opacity(unlocked ? 0.92 : 0.3), lineWidth: max(0.7, size * 0.025))
                    .frame(width: size, height: size)
            }

            // Main faceted badge body (octagon -> scalloped medallion -> prism seal)
            OctagonShape()
                .fill(coreGradient)
                .frame(width: medalSize, height: medalSize)

            // Tier III+: Engraved radial sunburst rays inside the enamel
            if spec.hasSunburst && unlocked {
                SunburstRaysShape(rays: tier >= 5 ? 16 : 12)
                    .stroke(spec.accentColor.opacity(tier >= 5 ? 0.26 : 0.18), lineWidth: max(0.5, size * 0.015))
                    .frame(width: medalSize * 0.84, height: medalSize * 0.84)
                    .clipShape(OctagonShape())
            }

            // Outer metallic bezel
            OctagonShape()
                .stroke(rimGradient, lineWidth: max(1.1, size * (tier >= 4 ? 0.055 : 0.042)))
                .frame(width: medalSize, height: medalSize)

            // Inner hairline inlay
            OctagonShape()
                .inset(by: max(2.2, medalSize * 0.1))
                .stroke(rimGradient.opacity(unlocked ? 0.55 : 0.22), lineWidth: max(0.5, size * 0.018))
                .frame(width: medalSize, height: medalSize)

            // Tier II+: Cardinal corner studs / Tier IV+: 8 jewel pips around bezel
            if unlocked && tier >= 2 && size >= 34 {
                let pipCount = spec.hasJewelPips ? 8 : 4
                ForEach(0 ..< pipCount, id: \.self) { idx in
                    let angle = (Double(idx) / Double(pipCount)) * 2.0 * .pi - .pi / 2.0
                    let radius = medalSize * 0.435
                    Diamond()
                        .fill(spec.accentColor)
                        .frame(width: max(2.4, size * 0.065), height: max(2.4, size * 0.065))
                        .offset(
                            x: CGFloat(cos(angle)) * radius,
                            y: CGFloat(sin(angle)) * radius
                        )
                }
            }

            // Center emblem icon
            VStack(spacing: size * 0.02) {
                if spec.hasCrownPip && size >= 44 {
                    Image(systemName: "crown.fill")
                        .font(.system(size: size * 0.13, weight: .bold))
                        .foregroundStyle(unlocked ? spec.accentColor : SalonTheme.ash)
                }
                Image(systemName: spec.symbol)
                    .font(.system(size: medalSize * (spec.hasCrownPip && size >= 44 ? 0.34 : 0.4), weight: .semibold))
                    .foregroundStyle(
                        unlocked
                            ? LinearGradient(
                                colors: [Color.white.opacity(0.95), spec.accentColor],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [SalonTheme.ash.opacity(0.65), SalonTheme.ash.opacity(0.35)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                    )
                    .shadow(color: unlocked ? spec.glowColor : .clear, radius: size * 0.08)
            }

            // Tier cartouche pip at bottom rim when large (Vault showcase / trophy case)
            if size >= 46 {
                Text(spec.roman)
                    .font(SalonTheme.displaySerif(max(8, size * 0.14), weight: .bold))
                    .foregroundStyle(unlocked ? SalonTheme.obsidian : SalonTheme.stone)
                    .padding(.horizontal, max(5, size * 0.1))
                    .padding(.vertical, max(1.5, size * 0.025))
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
