import SwiftUI

/// Games — Quick-play games hub featuring Zoo Derby (15-min Parimutuel Menagerie Race).
struct GamesScreen: View {
    @Environment(CasinoStore.self) private var store

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                if let banner = store.bannerMessage {
                    bannerView(banner)
                }

                derbyHeroCard
                laneGridSection
                betAndSettlePanel

                if !store.recentDerbyRaces.isEmpty {
                    recentRacesSection
                }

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

    // MARK: - Zoo Derby Hero Card

    private var derbyHeroCard: some View {
        let race = store.currentDerby
        let cd = ZooFormat.countdown(until: race.ends_at, now: store.nowUnix)

        return ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(SalonTheme.baizeGradient)
            BaizeWeaveOverlay()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            ArtDecoFrame(cornerInset: 14, borderOpacity: 0.6)
                .padding(8)

            VStack(spacing: 14) {
                HStack {
                    Text("ZOO DERBY · RACE #\(race.race_id)")
                        .font(SalonTheme.smallCaps(10, weight: .semibold))
                        .tracking(2.0)
                        .foregroundStyle(SalonTheme.gold.opacity(0.9))
                    Spacer()
                    Text("15M · NO CARETAKER")
                        .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                        .tracking(1.3)
                        .foregroundStyle(SalonTheme.ivory.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(SalonTheme.obsidian.opacity(0.45), in: Capsule())
                        .overlay(Capsule().stroke(SalonTheme.gold.opacity(0.3), lineWidth: 0.5))
                }

                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(ZooFormat.erth(race.totalPoolValue))
                            .font(SalonTheme.displaySerif(42, weight: .medium))
                            .foregroundStyle(SalonTheme.goldMetallic)
                            .contentTransition(.numericText())
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                        Text("ANML")
                            .font(SalonTheme.displaySerif(17, weight: .regular))
                            .foregroundStyle(SalonTheme.gold.opacity(0.85))
                    }

                    if race.rolloverValue > 0 {
                        Text("Includes +\(ZooFormat.erth(race.rolloverValue)) ANML Rollover")
                            .font(SalonTheme.tabular(11.5, weight: .medium))
                            .foregroundStyle(SalonTheme.emeraldAccent)
                    } else {
                        Text("Parimutuel Pool · \(race.total_bets) bets · \(race.unique_humans) humans")
                            .font(SalonTheme.tabular(11.5, weight: .regular))
                            .foregroundStyle(SalonTheme.ivory.opacity(0.76))
                    }
                }

                SalonDivider()
                    .padding(.horizontal, 12)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.isDerbyReadyToSettle ? "STATUS" : "RACE CLOSES IN")
                            .font(SalonTheme.smallCaps(9, weight: .semibold))
                            .tracking(1.5)
                            .foregroundStyle(SalonTheme.stone)
                        Text(
                            store.isDerbyReadyToSettle
                                ? "READY TO SETTLE"
                                : String(format: "%02dm %02ds", cd.minutes + cd.hours * 60, cd.seconds)
                        )
                        .font(SalonTheme.tabular(14, weight: .semibold))
                        .foregroundStyle(store.isDerbyReadyToSettle ? SalonTheme.emeraldAccent : SalonTheme.ivory)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text("DEALER TIP")
                            .font(SalonTheme.smallCaps(9, weight: .semibold))
                            .tracking(1.5)
                            .foregroundStyle(SalonTheme.stone)
                        Text("2% (\(ZooFormat.erth(race.dealerTipValue)) ANML)")
                            .font(SalonTheme.tabular(13, weight: .medium))
                            .foregroundStyle(SalonTheme.goldLight)
                    }
                }
            }
            .padding(20)
        }
        .shadow(color: Color.black.opacity(0.5), radius: 18, y: 10)
    }

    // MARK: - 6-Animal Parimutuel Grid

    private var laneGridSection: some View {
        let race = store.currentDerby
        let maxPool = max(1, race.lanes.map(\.poolValue).max() ?? 1)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PICK YOUR LANE · 2× PER BET")
                    .font(SalonTheme.smallCaps(10, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("MY BETS: \(store.myDerbyBets.count)")
                    .font(SalonTheme.tabular(11, weight: .semibold))
                    .foregroundStyle(SalonTheme.goldLight)
            }

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(race.lanes) { lane in
                    let selected = store.selectedDerbyLane == lane.lane
                    let myCount = store.myDerbyBets.filter { $0.lane == lane.lane }.count
                    let ratio = race.totalPoolValue > 0 ? Double(lane.poolValue) / Double(maxPool) : 0

                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.selectedDerbyLane = lane.lane
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: lane.symbol)
                                    .font(.system(size: 13))
                                    .foregroundStyle(selected ? SalonTheme.goldLight : SalonTheme.goldMuted)
                                Text(lane.name.uppercased())
                                    .font(SalonTheme.smallCaps(10.5, weight: .bold))
                                    .tracking(1.4)
                                    .foregroundStyle(SalonTheme.ivory)
                                Spacer()
                                Text(race.multiplierText(for: lane))
                                    .font(SalonTheme.mono(11, weight: .semibold))
                                    .foregroundStyle(SalonTheme.emeraldAccent)
                            }

                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(SalonTheme.obsidian)
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(selected ? SalonTheme.gold : SalonTheme.goldMuted.opacity(0.65))
                                        .frame(width: max(0, geo.size.width * ratio))
                                }
                            }
                            .frame(height: 5)

                            HStack {
                                Text("\(ZooFormat.erth(lane.poolValue)) ANML")
                                    .font(SalonTheme.tabular(11, weight: .medium))
                                    .foregroundStyle(SalonTheme.stone)
                                Spacer()
                                if myCount > 0 {
                                    Text("\(myCount) BET\(myCount == 1 ? "" : "S")")
                                        .font(SalonTheme.smallCaps(8.5, weight: .bold))
                                        .foregroundStyle(SalonTheme.emeraldAccent)
                                } else {
                                    Text("\(lane.bet_count)")
                                        .font(SalonTheme.mono(10))
                                        .foregroundStyle(SalonTheme.ash)
                                }
                            }
                        }
                        .padding(13)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(selected ? SalonTheme.obsidianElevated : SalonTheme.obsidianSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(
                                    selected ? SalonTheme.gold.opacity(0.85) : SalonTheme.obsidianHairline,
                                    lineWidth: selected ? 1.2 : 0.7
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Bet & Settle Controls

    private var betAndSettlePanel: some View {
        let race = store.currentDerby
        let selected = race.lanes.first(where: { $0.lane == store.selectedDerbyLane }) ?? race.lanes[0]
        let betIdx = store.nextDerbyBetIndex
        let price = store.nextDerbyPriceUanml
        let burnPct = betIdx == 1 ? 10 : 15

        return VStack(spacing: 12) {
            SalonGoldButton(
                title: store.wallet == nil
                    ? "Connect Earth Wallet"
                    : "Bet #\(betIdx) on \(selected.name) · \(ZooFormat.erth(price)) ANML (\(burnPct)% burn)"
            ) {
                store.placeDerbyBet(lane: selected.lane)
            }

            SalonOutlineButton(
                title: store.isSettlingDerby
                    ? "Fetching drand & Settling…"
                    : "Settle Race #\(race.race_id) · Earn 2% Tip",
                icon: "flag.checkered"
            ) {
                Task { await store.settleDerbyRace() }
            }
        }
    }

    // MARK: - Recent Settled Races

    private var recentRacesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("RECENT RACES")
                .font(SalonTheme.smallCaps(10, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(SalonTheme.gold)

            ForEach(store.recentDerbyRaces.prefix(5)) { r in
                let winName = r.winning_lane.flatMap { idx in
                    r.lanes.first(where: { $0.lane == idx })?.name
                } ?? "—"
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Race #\(r.race_id) · \(winName) Won")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SalonTheme.ivory)
                        Text("drand #\(r.target_drand_round)\(r.rolled_over ? " · Rolled Over" : "")")
                            .font(SalonTheme.mono(10.5))
                            .foregroundStyle(SalonTheme.ash)
                    }
                    Spacer()
                    Text("\(ZooFormat.erth(r.totalPoolValue)) ANML")
                        .font(SalonTheme.tabular(12.5, weight: .semibold))
                        .foregroundStyle(SalonTheme.goldLight)
                }
                .padding(14)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(SalonTheme.obsidianHairline, lineWidth: 0.7)
                )
            }
        }
    }
}
