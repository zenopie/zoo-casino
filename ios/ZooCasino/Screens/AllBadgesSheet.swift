import SwiftUI

/// Dedicated Vault gallery for browsing all 50 Zoo Casino escalating badges across 5 Prestige Eras.
struct AllBadgesSheet: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var selectedEra: ZooBadgeEra? = {
        #if targetEnvironment(simulator)
        let raw = UserDefaults.standard.integer(forKey: "demoBadgesEra")
        if raw > 0 { return ZooBadgeEra(rawValue: raw) }
        #endif
        return nil
    }()

    @State private var spotlightTier: Int? = nil

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    private var visibleEras: [ZooBadgeEra] {
        if let selectedEra { return [selectedEra] }
        return ZooBadgeEra.allCases
    }

    var body: some View {
        let highest = store.highestUnlockedBadgeTier

        ZStack {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar(highest: highest)
                eraFilterStrip

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        if let tier = spotlightTier {
                            spotlightCard(tier: tier, unlocked: tier <= highest)
                        }

                        ForEach(visibleEras) { era in
                            eraSection(era, highest: highest)
                        }

                        Spacer(minLength: 28)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 14)
                }
            }
        }
    }

    private func headerBar(highest: Int) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ALL \(ZooBadgeSpec.totalBadges) BADGES")
                    .font(SalonTheme.displaySerif(20, weight: .semibold))
                    .tracking(2.2)
                    .foregroundStyle(SalonTheme.goldMetallic)
                Text("\(min(ZooBadgeSpec.totalBadges, highest)) / \(ZooBadgeSpec.totalBadges) unlocked · Tap any badge for details")
                    .font(.system(size: 11.5))
                    .foregroundStyle(SalonTheme.stone)
            }
            Spacer()
            Button("Done") {
                dismiss()
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(SalonTheme.goldLight)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    private var eraFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                eraPill(label: "ALL (50)", active: selectedEra == nil) {
                    selectedEra = nil
                }
                ForEach(ZooBadgeEra.allCases) { era in
                    let r = era.tierRange
                    eraPill(label: "\(r.lowerBound)–\(r.upperBound)", active: selectedEra == era) {
                        selectedEra = era
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
    }

    private func eraPill(label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeInOut(duration: 0.16)) { action() }
        } label: {
            Text(label)
                .font(SalonTheme.smallCaps(9.5, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(active ? SalonTheme.obsidian : SalonTheme.stone)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(active ? AnyShapeStyle(SalonTheme.goldMetallic) : AnyShapeStyle(SalonTheme.obsidianSurface))
                )
                .overlay(
                    Capsule().stroke(active ? Color.clear : SalonTheme.obsidianHairline, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
    }

    private func spotlightCard(tier: Int, unlocked: Bool) -> some View {
        let spec = ZooBadgeSpec.forTier(tier)
        let (_, priceUanml) = ZooFormat.steppedTier(basePriceUanml: store.basePriceUanml, ticketIndex: tier)
        let totalAnml = tier <= 1 ? 0 : (tier * (tier - 1)) / 2

        return HStack(spacing: 16) {
            MenagerieCrest(tier: tier, size: 78, unlocked: true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text("#\(tier) · TIER \(spec.roman)")
                        .font(SalonTheme.smallCaps(9, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(SalonTheme.gold)
                    Spacer()
                    Text(unlocked ? "UNLOCKED" : "LOCKED")
                        .font(SalonTheme.smallCaps(8.5, weight: .bold))
                        .tracking(1.1)
                        .foregroundStyle(unlocked ? SalonTheme.emeraldAccent : SalonTheme.stone)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(unlocked ? SalonTheme.emeraldAccent.opacity(0.16) : SalonTheme.obsidianElevated)
                        )
                }

                Text(spec.name)
                    .font(SalonTheme.displaySerif(22, weight: .semibold))
                    .foregroundStyle(SalonTheme.ivory)

                Text(spec.metalLabel)
                    .font(SalonTheme.smallCaps(9, weight: .semibold))
                    .tracking(1.3)
                    .foregroundStyle(spec.accentColor)

                Text(priceUanml == 0 ? "FREE · Ticket #1" : "Ticket #\(tier): \(ZooFormat.anml(priceUanml)) ANML · \(totalAnml.formatted()) ANML total")
                    .font(SalonTheme.tabular(11, weight: .medium))
                    .foregroundStyle(SalonTheme.stone)
                    .padding(.top, 2)
            }
        }
        .padding(16)
        .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(spec.accentColor.opacity(0.5), lineWidth: 1.0)
        )
    }

    private func eraSection(_ era: ZooBadgeEra, highest: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(era.title)
                    .font(SalonTheme.smallCaps(10, weight: .bold))
                    .tracking(1.8)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text(era.subtitle)
                    .font(SalonTheme.tabular(10, weight: .semibold))
                    .foregroundStyle(SalonTheme.stone)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(era.tierRange, id: \.self) { tier in
                    badgeCell(tier: tier, unlocked: tier <= highest, isHighest: tier == highest)
                }
            }
        }
    }

    private func badgeCell(tier: Int, unlocked: Bool, isHighest: Bool) -> some View {
        let spec = ZooBadgeSpec.forTier(tier)
        let (_, priceUanml) = ZooFormat.steppedTier(basePriceUanml: store.basePriceUanml, ticketIndex: tier)
        let selected = spotlightTier == tier

        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.16)) {
                spotlightTier = (spotlightTier == tier) ? nil : tier
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 7) {
                    MenagerieCrest(tier: tier, size: 54, unlocked: true)
                        .opacity(unlocked ? 1.0 : 0.78)
                        .padding(.top, 4)

                    VStack(spacing: 2) {
                        Text(spec.name.uppercased())
                            .font(SalonTheme.smallCaps(9, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(unlocked ? SalonTheme.ivory : SalonTheme.stone)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        Text(priceUanml == 0 ? "FREE" : "\(ZooFormat.anml(priceUanml)) ANML")
                            .font(SalonTheme.tabular(9.5, weight: .semibold))
                            .foregroundStyle(priceUanml == 0 ? SalonTheme.emeraldAccent : (unlocked ? spec.accentColor : SalonTheme.ash))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .padding(.horizontal, 6)

                Image(systemName: unlocked ? "checkmark.circle.fill" : "lock.fill")
                    .font(.system(size: unlocked ? 11 : 9, weight: .semibold))
                    .foregroundStyle(unlocked ? SalonTheme.emeraldAccent : SalonTheme.ash.opacity(0.75))
                    .padding(7)
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected || isHighest ? SalonTheme.obsidianElevated : SalonTheme.obsidianSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        selected
                            ? SalonTheme.gold
                            : (isHighest ? spec.accentColor.opacity(0.75) : (unlocked ? spec.accentColor.opacity(0.28) : SalonTheme.obsidianHairline)),
                        lineWidth: (selected || isHighest) ? 1.1 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
