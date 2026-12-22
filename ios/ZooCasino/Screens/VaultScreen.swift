import SwiftUI

/// The Vault — active round embossed ticket stubs & provably fair past draws.
struct VaultScreen: View {
    @Environment(CasinoStore.self) private var store
    @State private var showAllBadges: Bool = {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.bool(forKey: "demoAllBadges")
        #else
        return false
        #endif
    }()

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                Text("THE VAULT")
                    .font(SalonTheme.displaySerif(22, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(SalonTheme.goldMetallic)

                badgeShowcasePair
                allBadgesGalleryButton
                activeTicketsSection
                pastDrawsSection
                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .refreshable { await store.refresh() }
        .sheet(isPresented: $showAllBadges) {
            AllBadgesSheet()
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - All 50 Badges Entry Button

    private var allBadgesGalleryButton: some View {
        let unlockedCount = min(ZooBadgeSpec.totalBadges, store.highestUnlockedBadgeTier)
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            showAllBadges = true
        } label: {
            HStack(spacing: 14) {
                // Overlapping preview medallions across eras
                HStack(spacing: -8) {
                    MenagerieCrest(tier: 1, size: 32, unlocked: true)
                    MenagerieCrest(tier: 14, size: 32, unlocked: true)
                    MenagerieCrest(tier: 30, size: 32, unlocked: true)
                    MenagerieCrest(tier: 50, size: 32, unlocked: true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("ALL \(ZooBadgeSpec.totalBadges) BADGES")
                        .font(SalonTheme.smallCaps(10.5, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(SalonTheme.goldLight)
                    Text("\(unlockedCount) / \(ZooBadgeSpec.totalBadges) unlocked · View collection")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SalonTheme.stone)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SalonTheme.gold.opacity(0.8))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(SalonTheme.goldDim.opacity(0.65), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Current Round Badge & All-Time Highest Badge

    private var badgeShowcasePair: some View {
        let current = store.currentRoundBadgeTier
        let highest = store.highestUnlockedBadgeTier

        return HStack(spacing: 12) {
            badgeShowcaseTile(
                heading: "CURRENT BADGE",
                caption: current > 0 ? "Round \(store.currentRound.round_id)" : "Free ticket ready",
                tier: current,
                isHeroBaize: false
            )
            badgeShowcaseTile(
                heading: "HIGHEST BADGE",
                caption: highest > 0 ? "All-time peak" : "Unclaimed",
                tier: highest,
                isHeroBaize: highest > 0
            )
        }
    }

    private func badgeShowcaseTile(
        heading: String,
        caption: String,
        tier: Int,
        isHeroBaize: Bool
    ) -> some View {
        let unlocked = tier > 0
        let spec = ZooBadgeSpec.forTier(max(1, tier))

        return ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    isHeroBaize
                        ? SalonTheme.baizeGradient
                        : LinearGradient(
                            colors: [SalonTheme.obsidianSurface, SalonTheme.obsidian],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                )
            if isHeroBaize {
                BaizeWeaveOverlay()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                ArtDecoFrame(cornerInset: 10, borderOpacity: 0.5)
                    .padding(6)
            }

            VStack(spacing: 10) {
                Text(heading)
                    .font(SalonTheme.smallCaps(8.5, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(SalonTheme.gold)

                MenagerieCrest(tier: max(1, tier), size: 78, unlocked: unlocked)
                    .padding(.vertical, 2)

                VStack(spacing: 3) {
                    Text(unlocked ? spec.name : "None")
                        .font(SalonTheme.displaySerif(20, weight: .semibold))
                        .foregroundStyle(unlocked ? SalonTheme.ivory : SalonTheme.stone)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(unlocked ? spec.metalLabel : caption.uppercased())
                        .font(SalonTheme.smallCaps(8, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(unlocked ? spec.accentColor : SalonTheme.emeraldAccent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if unlocked {
                        Text(caption)
                            .font(.system(size: 10.5))
                            .foregroundStyle(SalonTheme.stone)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    unlocked ? spec.accentColor.opacity(isHeroBaize ? 0.5 : 0.32) : SalonTheme.obsidianHairline,
                    lineWidth: isHeroBaize ? 1.0 : 0.8
                )
        )
        .shadow(color: unlocked && isHeroBaize ? spec.glowColor.opacity(0.42) : .clear, radius: 14, y: 6)
    }

    private var activeTicketsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("ROUND \(store.currentRound.round_id) STUBS")
                    .font(SalonTheme.smallCaps(10, weight: .semibold))
                    .tracking(2.0)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("\(store.myTickets.count) ACTIVE")
                    .font(SalonTheme.tabular(10.5, weight: .semibold))
                    .foregroundStyle(SalonTheme.stone)
            }

            if store.myTickets.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "ticket")
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(SalonTheme.goldMuted)
                    Text("No tickets yet")
                        .font(SalonTheme.displaySerif(16, weight: .medium))
                        .foregroundStyle(SalonTheme.ivory)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .padding(.horizontal, 20)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
                )
            } else {
                ForEach(store.myTickets) { ticket in
                    embossedTicketStub(ticket)
                }
            }
        }
    }

    private func embossedTicketStub(_ ticket: TicketRecord) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(SalonTheme.baizeGradient)
            ArtDecoFrame(cornerInset: 9, borderOpacity: 0.5)
                .padding(5)

            HStack(spacing: 14) {
                MenagerieCrest(tier: Int(ticket.ticket_index), size: 38)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("TICKET #\(ticket.ticket_index)")
                            .font(SalonTheme.smallCaps(11, weight: .bold))
                            .tracking(1.6)
                            .foregroundStyle(SalonTheme.goldLight)
                    }
                    Text(ticket.paidValue == 0 ? "FREE  ·  Shielded entry" : "\(ZooFormat.anml(ticket.paidValue)) ANML  ·  Shielded entry")
                        .font(SalonTheme.tabular(12, weight: .medium))
                        .foregroundStyle(ticket.paidValue == 0 ? SalonTheme.emeraldAccent : SalonTheme.ivory)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 3) {
                    Text(String(format: "#%04d", ticket.ticket_id))
                        .font(SalonTheme.mono(12, weight: .semibold))
                        .foregroundStyle(SalonTheme.gold)
                    Text("SHIELDED")
                        .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(SalonTheme.emeraldAccent)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
        }
    }

    private var pastDrawsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("RECENT SETTLEMENTS")
                .font(SalonTheme.smallCaps(10, weight: .semibold))
                .tracking(2.0)
                .foregroundStyle(SalonTheme.gold)

            if store.recentDraws.isEmpty {
                Text("No settled rounds yet")
                    .font(.system(size: 13))
                    .foregroundStyle(SalonTheme.stone)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
                    .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
                    )
            } else {
            ForEach(store.recentDraws) { draw in
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Round \(draw.round_id)")
                            .font(SalonTheme.displaySerif(18, weight: .semibold))
                            .foregroundStyle(SalonTheme.ivory)
                        Spacer()
                        Text(draw.jackpot_won ? "JACKPOT CLAIMED" : "JACKPOT ROLLED OVER")
                            .font(SalonTheme.smallCaps(9, weight: .bold))
                            .tracking(1.4)
                            .foregroundStyle(draw.jackpot_won ? SalonTheme.goldLight : SalonTheme.stone)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(draw.jackpot_won ? SalonTheme.gold.opacity(0.18) : SalonTheme.obsidianElevated)
                            )
                    }

                    HStack {
                        Text("\(draw.unique_humans) humans · \(draw.total_tickets) tickets")
                            .font(.system(size: 12))
                            .foregroundStyle(SalonTheme.stone)
                        Spacer()
                        Text("\(ZooFormat.erthWhole(draw.roundBurnedValue)) ERTH burned")
                            .font(SalonTheme.tabular(12, weight: .medium))
                            .foregroundStyle(SalonTheme.oxbloodBright)
                    }

                    SalonDivider()

                    ForEach(draw.winners) { w in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(w.handle == "Anonymous" ? "Anonymous" : "@\(w.handle)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(SalonTheme.ivory)
                                Text(w.prize_tier)
                                    .font(.system(size: 11))
                                    .foregroundStyle(w.prize_tier == "Grand Jackpot" ? SalonTheme.gold : SalonTheme.stone)
                            }
                            Spacer()
                            Text("+\(ZooFormat.anml(w.amountValue)) ANML")
                                .font(SalonTheme.tabular(13, weight: .semibold))
                                .foregroundStyle(SalonTheme.goldLight)
                        }
                    }

                    if let rand = draw.randomness_hex {
                        let verified = FairnessVerifier.verify(draw: draw)
                        HStack(spacing: 6) {
                            Image(systemName: verified?.matchesOnChain == true ? "checkmark.seal.fill" : "checkmark.seal")
                                .font(.system(size: 10.5))
                                .foregroundStyle(SalonTheme.emeraldAccent)
                            Text("drand #\(draw.target_drand_round) · \(String(rand.prefix(12)))…")
                                .font(SalonTheme.mono(10))
                                .foregroundStyle(SalonTheme.ash)
                            Spacer()
                            if verified?.matchesOnChain == true {
                                Text("MATH VERIFIED")
                                    .font(SalonTheme.smallCaps(8.5, weight: .bold))
                                    .tracking(1.1)
                                    .foregroundStyle(SalonTheme.emeraldAccent)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(16)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
                )
            }
            }
        }
    }
}
