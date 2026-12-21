import SwiftUI

/// The Salon — Zoo Casino's primary gaming hall.
///
/// Generous negative space, smoked emerald baccarat baize hero jackpot card,
/// subtle Caretaker inflow ticker, and The Escalator doubling-ticket rail.
struct SalonScreen: View {
    @Environment(CasinoStore.self) private var store

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                if let banner = store.bannerMessage {
                    bannerView(banner)
                }
                grandJackpotCard
                roundMetricsStrip
                miniPrizesCard
                escalatorSection
                acquireTicketPanel
                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .refreshable { await store.refresh() }
    }

    private func bannerView(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkle")
                .font(.system(size: 11))
                .foregroundStyle(SalonTheme.gold)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(SalonTheme.stone)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                store.bannerMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SalonTheme.ash)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(SalonTheme.goldDim.opacity(0.6), lineWidth: 0.6)
        )
    }

    // MARK: - Hero Grand Jackpot Card (Smoked Emerald Baize)

    private var grandJackpotCard: some View {
        let round = store.currentRound
        let cd = ZooFormat.countdown(until: round.ends_at, now: store.nowUnix)

        return ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(SalonTheme.baizeGradient)
            BaizeWeaveOverlay()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            ArtDecoFrame(cornerInset: 14, borderOpacity: 0.6)
                .padding(8)

            VStack(spacing: 16) {
                HStack {
                    Text("ROUND \(round.round_id)")
                        .font(SalonTheme.smallCaps(10, weight: .semibold))
                        .tracking(2.0)
                        .foregroundStyle(SalonTheme.gold.opacity(0.85))
                    Spacer()
                    Text("SHIELDED")
                        .font(SalonTheme.smallCaps(9, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(SalonTheme.ivory.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(SalonTheme.obsidian.opacity(0.45), in: Capsule())
                        .overlay(Capsule().stroke(SalonTheme.gold.opacity(0.3), lineWidth: 0.5))
                }

                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(ZooFormat.anml(round.grandJackpotValue))
                            .font(SalonTheme.displaySerif(46, weight: .medium))
                            .foregroundStyle(SalonTheme.goldMetallic)
                            .contentTransition(.numericText())
                            .minimumScaleFactor(0.65)
                            .lineLimit(1)
                        Text("ANML")
                            .font(SalonTheme.displaySerif(18, weight: .regular))
                            .foregroundStyle(SalonTheme.gold.opacity(0.85))
                    }

                    if let spot = store.liveOneAnmlUerth, round.grandJackpotValue > 0 {
                        Text("≈ \(ZooFormat.erthEquivalent(uanml: round.grandJackpotValue, oneAnmlUerth: spot)) ERTH  ·  +\(ZooFormat.anml(round.guaranteedPoolValue)) ANML Minis")
                            .font(SalonTheme.tabular(12, weight: .regular))
                            .foregroundStyle(SalonTheme.ivory.opacity(0.78))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else {
                        Text("+\(ZooFormat.anml(round.guaranteedPoolValue)) ANML Mini Pool")
                            .font(SalonTheme.tabular(12, weight: .regular))
                            .foregroundStyle(SalonTheme.ivory.opacity(0.78))
                    }
                }
                .padding(.vertical, 4)

                SalonDivider()
                    .padding(.horizontal, 12)

                // Countdown & Caretaker Stream Row
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CLOSES IN")
                            .font(SalonTheme.smallCaps(9, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(SalonTheme.stone)
                        Text(String(format: "%02dd %02dh %02dm %02ds", cd.days, cd.hours, cd.minutes, cd.seconds))
                            .font(SalonTheme.tabular(14, weight: .semibold))
                            .foregroundStyle(SalonTheme.ivory)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        Text("CARETAKER")
                            .font(SalonTheme.smallCaps(9, weight: .semibold))
                            .tracking(1.6)
                            .foregroundStyle(SalonTheme.stone)
                        Text(caretakerRateLabel)
                            .font(SalonTheme.tabular(13, weight: .medium))
                            .foregroundStyle(SalonTheme.goldLight)
                    }
                }
            }
            .padding(22)
        }
        .shadow(color: Color.black.opacity(0.55), radius: 22, y: 12)
    }

    private var caretakerRateLabel: String {
        let rate = store.caretakerHourlyAnml
        if rate <= 0 { return "+0 ANML/hr" }
        if rate >= 10 { return String(format: "+%.1f ANML/hr", rate) }
        return String(format: "+%.2f ANML/hr", rate)
    }

    // MARK: - Round Metrics Strip

    private var roundMetricsStrip: some View {
        let round = store.currentRound
        let hitPct = min(100.0, (Double(round.total_tickets) / 50.0) * 100.0)
        let hitText = hitPct >= 10 ? String(format: "%.0f%%", hitPct) : String(format: "%.1f%%", hitPct)
        return HStack(spacing: 10) {
            metricTile(
                label: "TICKET #1",
                value: "FREE",
                detail: "1 per human",
                accent: SalonTheme.emeraldAccent
            )
            metricTile(
                label: "PLAYERS",
                value: "\(round.unique_humans)",
                detail: "\(round.total_tickets) tickets"
            )
            metricTile(
                label: "HIT ODDS",
                value: hitText,
                detail: "jackpot",
                accent: SalonTheme.goldLight
            )
        }
    }

    private func metricTile(label: String, value: String, detail: String, accent: Color = SalonTheme.ivory) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(SalonTheme.ash)
            Text(value)
                .font(SalonTheme.tabular(14.5, weight: .semibold))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(detail)
                .font(.system(size: 10.5))
                .foregroundStyle(SalonTheme.stone)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
        )
    }

    // MARK: - Mini Prizes (Split by Ticket Every Round)

    private var miniPrizesCard: some View {
        let pool = store.currentRound.guaranteedPoolValue
        let tickets = store.currentRound.total_tickets
        let miniCount = min(5, max(0, Int(tickets > 0 ? tickets - 1 : 5)))
        let mainShare = miniCount == 0 ? pool : (pool * 60) / 100
        let miniTotal = miniCount == 0 ? 0 : (pool * 40) / 100
        let perMini = miniCount > 0 ? miniTotal / UInt64(miniCount) : 0

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MINI PRIZES")
                    .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("EVERY ROUND")
                    .font(SalonTheme.smallCaps(8.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(SalonTheme.emeraldAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(SalonTheme.emeraldAccent.opacity(0.14), in: Capsule())
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("MAIN · 60%")
                        .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(SalonTheme.ash)
                    Text("\(ZooFormat.anml(mainShare)) ANML")
                        .font(SalonTheme.tabular(15, weight: .semibold))
                        .foregroundStyle(SalonTheme.goldLight)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(SalonTheme.obsidianHairline)
                    .frame(width: 0.8, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(max(1, miniCount)) MINIS · 40%")
                        .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(SalonTheme.ash)
                    Text("\(ZooFormat.anml(perMini)) ANML ea")
                        .font(SalonTheme.tabular(15, weight: .semibold))
                        .foregroundStyle(SalonTheme.ivory)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
        )
    }

    // MARK: - The Escalator (Doubling Ticket Rail)

    private var escalatorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("TICKETS · +1 ANML PER STEP")
                    .font(SalonTheme.smallCaps(10, weight: .semibold))
                    .tracking(2.0)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("HELD: \(store.ownedCount)")
                    .font(SalonTheme.tabular(11, weight: .semibold))
                    .foregroundStyle(SalonTheme.goldLight)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(store.escalatorTiers) { tier in
                        escalatorPlaque(tier)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func escalatorPlaque(_ tier: EscalatorTier) -> some View {
        let buyStart = store.nextTicketIndex
        let buyEnd = buyStart + store.clampedTicketQuantity - 1
        let inSelectedBundle = !tier.owned && tier.ticketIndex >= buyStart && tier.ticketIndex <= buyEnd
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            withAnimation(.easeOut(duration: 0.18)) {
                store.previewTierIndex = tier.ticketIndex
                if !tier.owned {
                    let desiredQty = max(1, tier.ticketIndex - store.ownedCount)
                    store.ticketQuantity = min(store.maxSelectableQuantity, desiredQty)
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    MenagerieCrest(tier: tier.ticketIndex, size: 34)
                    Spacer()
                    if tier.owned {
                        Text("HELD")
                            .font(SalonTheme.smallCaps(8.5, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(SalonTheme.emeraldAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(SalonTheme.emeraldAccent.opacity(0.14), in: Capsule())
                    } else if inSelectedBundle {
                        Text(tier.isFree ? "FREE" : (tier.isNextToBuy && store.clampedTicketQuantity == 1 ? "NEXT" : "IN BAG"))
                            .font(SalonTheme.smallCaps(8.5, weight: .bold))
                            .tracking(1.2)
                            .foregroundStyle(SalonTheme.obsidian)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                tier.isFree ? AnyShapeStyle(SalonTheme.emeraldAccent) : AnyShapeStyle(SalonTheme.goldMetallic),
                                in: Capsule()
                            )
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(tier.title.uppercased())
                        .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(SalonTheme.stone)
                    Text(tier.priceDisplay)
                        .font(SalonTheme.displaySerif(19, weight: .semibold))
                        .foregroundStyle(tier.isFree ? SalonTheme.emeraldAccent : SalonTheme.ivory)
                    Text("Ticket #\(tier.ticketIndex)")
                        .font(SalonTheme.tabular(11, weight: .medium))
                        .foregroundStyle(SalonTheme.gold)
                }
            }
            .padding(14)
            .frame(width: 138)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(inSelectedBundle ? SalonTheme.obsidianElevated : SalonTheme.obsidianSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(
                        inSelectedBundle ? SalonTheme.gold.opacity(0.85) : SalonTheme.obsidianHairline,
                        lineWidth: inSelectedBundle ? 1.2 : 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Acquire Ticket Panel

    private var acquireTicketPanel: some View {
        let next = store.nextTierToBuy
        let qty = store.clampedTicketQuantity
        let endIdx = next.ticketIndex + qty - 1
        let totalUanml = store.selectedBuyTotalUanml
        let currentOdds = ZooFormat.oddsPercent(ticketsOwned: store.ownedCount, totalTickets: store.currentRound.total_tickets)
        let projectedOdds = ZooFormat.oddsPercent(ticketsOwned: store.ownedCount, totalTickets: store.currentRound.total_tickets, adding: qty)
        let ticketRangeLabel = qty == 1 ? "Ticket #\(next.ticketIndex)" : "Tickets #\(next.ticketIndex)–#\(endIdx)"

        return VStack(spacing: 14) {
            VStack(spacing: 10) {
                if store.isLotteryBettingOpen {
                    HStack {
                        Text("Quantity")
                            .font(.system(size: 12.5))
                            .foregroundStyle(SalonTheme.stone)
                        Spacer()
                        HStack(spacing: 12) {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                store.ticketQuantity = max(1, qty - 1)
                            } label: {
                                Image(systemName: "minus")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(qty > 1 ? SalonTheme.goldLight : SalonTheme.ash)
                                    .frame(width: 26, height: 26)
                                    .background(SalonTheme.obsidianElevated, in: Circle())
                                    .overlay(Circle().stroke(SalonTheme.obsidianHairline, lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                            .disabled(qty <= 1)

                            Text("\(qty)")
                                .font(SalonTheme.tabular(14, weight: .semibold))
                                .foregroundStyle(SalonTheme.ivory)
                                .frame(minWidth: 20)

                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                store.ticketQuantity = min(store.maxSelectableQuantity, qty + 1)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(qty < store.maxSelectableQuantity ? SalonTheme.goldLight : SalonTheme.ash)
                                    .frame(width: 26, height: 26)
                                    .background(SalonTheme.obsidianElevated, in: Circle())
                                    .overlay(Circle().stroke(SalonTheme.obsidianHairline, lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                            .disabled(qty >= store.maxSelectableQuantity)
                        }
                    }
                }

                detailRow(
                    ticketRangeLabel,
                    totalUanml == 0 ? "FREE" : "\(ZooFormat.anml(totalUanml)) ANML",
                    valueColor: totalUanml == 0 ? SalonTheme.emeraldAccent : SalonTheme.ivory
                )
                detailRow(
                    "Win Share",
                    store.ownedCount > 0 ? "\(currentOdds) → \(projectedOdds)" : projectedOdds,
                    valueColor: SalonTheme.goldLight
                )
            }
            .padding(16)
            .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(SalonTheme.goldDim.opacity(0.55), lineWidth: 0.7)
            )

            if store.isLotteryReadyToSettle {
                SalonGoldButton(
                    title: store.isSettlingLottery
                        ? "Fetching drand & Settling…"
                        : "Settle Round #\(store.currentRound.round_id)"
                ) {
                    Task { await store.settleLotteryRound() }
                }
            } else if store.isLotteryInLockdown {
                let cd = ZooFormat.countdown(until: store.currentRound.ends_at, now: store.nowUnix)
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(SalonTheme.gold)
                    Text(String(format: "TICKETS LOCKED · DRAW IN %02ds", cd.seconds))
                        .font(SalonTheme.smallCaps(10.5, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(SalonTheme.goldLight)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(SalonTheme.gold.opacity(0.45), lineWidth: 0.8)
                )
            } else {
                SalonGoldButton(
                    title: store.wallet == nil
                        ? "Connect Earth Wallet"
                        : totalUanml == 0
                            ? "Claim Free Ticket #1"
                            : "Buy \(qty == 1 ? "Ticket #\(next.ticketIndex)" : "\(qty) Tickets") · \(ZooFormat.anml(totalUanml)) ANML"
                ) {
                    store.acquireNextTicket()
                }
            }
        }
    }

    private func detailRow(_ label: String, _ value: String, valueColor: Color = SalonTheme.ivory) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(SalonTheme.stone)
            Spacer()
            Text(value)
                .font(SalonTheme.tabular(12.5, weight: .medium))
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
        }
    }
}
