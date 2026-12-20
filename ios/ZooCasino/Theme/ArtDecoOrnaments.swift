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

/// Minimalist engraved Art Deco crest representing Zoo Casino's Menagerie tiers.
struct MenagerieCrest: View {
    let tier: Int
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            // Outer octagonal brass seal
            OctagonShape()
                .stroke(SalonTheme.goldMetallic, lineWidth: 1.0)
                .frame(width: size, height: size)
            OctagonShape()
                .inset(by: 2.5)
                .stroke(SalonTheme.gold.opacity(0.3), lineWidth: 0.5)
                .frame(width: size, height: size)

            Text(romanNumeral(for: tier))
                .font(SalonTheme.displaySerif(size * 0.36, weight: .semibold))
                .foregroundStyle(SalonTheme.goldLight)
        }
    }

    private func romanNumeral(for n: Int) -> String {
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
