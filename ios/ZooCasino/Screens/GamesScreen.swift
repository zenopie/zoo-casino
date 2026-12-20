import SwiftUI

enum ZooGameKind: String, CaseIterable, Identifiable {
    case lottery, derby
    var id: String { rawValue }

    var title: String {
        switch self {
        case .lottery: "Weekly Lottery"
        case .derby: "Zoo Derby"
        }
    }

    var subtitle: String {
        switch self {
        case .lottery: "Caretaker-boosted rollover jackpot · 1 ANML 2× ladder"
        case .derby: "15-min 6-runner parimutuel race · 0.25 ANML 2× ladder"
        }
    }

    var icon: String {
        switch self {
        case .lottery: "crown.fill"
        case .derby: "flag.checkered"
        }
    }
}

/// Games Lobby — clean list of Zoo Casino games (Weekly Lottery, Zoo Derby, and future games).
struct GamesScreen: View {
    @Environment(CasinoStore.self) private var store
    @State private var activeGame: ZooGameKind? = nil

    var body: some View {
        if let game = activeGame {
            VStack(spacing: 0) {
                // Compact back rail under the persistent top bar
                HStack(spacing: 8) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            activeGame = nil
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13, weight: .semibold))
                            Text("GAMES")
                                .font(SalonTheme.smallCaps(10, weight: .bold))
                                .tracking(1.4)
                        }
                        .foregroundStyle(SalonTheme.goldLight)
                        .padding(.vertical, 6)
                        .padding(.trailing, 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Text(game.title.uppercased())
                        .font(SalonTheme.smallCaps(10, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(SalonTheme.stone)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 6)

                Group {
                    switch game {
                    case .lottery:
                        SalonScreen()
                    case .derby:
                        ZooDerbyView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            gamesLobbyList
        }
    }

    private var gamesLobbyList: some View {
        let round = store.currentRound
        let roundCd = ZooFormat.countdown(until: round.ends_at, now: store.nowUnix)
        let race = store.currentDerby
        let raceCd = ZooFormat.countdown(until: race.ends_at, now: store.nowUnix)

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("GAMES")
                    .font(SalonTheme.displaySerif(22, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(SalonTheme.goldMetallic)

                // 1. Weekly Lottery Card
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.18)) {
                        activeGame = .lottery
                    }
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(SalonTheme.baizeGradient)
                        BaizeWeaveOverlay()
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        ArtDecoFrame(cornerInset: 10, borderOpacity: 0.5)
                            .padding(6)

                        VStack(alignment: .leading, spacing: 14) {
                            HStack(alignment: .center) {
                                HStack(spacing: 8) {
                                    Image(systemName: "crown.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(SalonTheme.goldLight)
                                    Text("WEEKLY LOTTERY")
                                        .font(SalonTheme.smallCaps(11, weight: .bold))
                                        .tracking(1.8)
                                        .foregroundStyle(SalonTheme.goldLight)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(SalonTheme.gold.opacity(0.8))
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(ZooFormat.erthWhole(round.grandJackpotValue))
                                    .font(SalonTheme.displaySerif(34, weight: .medium))
                                    .foregroundStyle(SalonTheme.goldMetallic)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                Text("ERTH")
                                    .font(SalonTheme.displaySerif(15, weight: .regular))
                                    .foregroundStyle(SalonTheme.gold.opacity(0.85))
                            }

                            SalonDivider()

                            HStack {
                                Text("ROUND \(round.round_id) · \(round.total_tickets) TICKETS")
                                    .font(SalonTheme.mono(10.5))
                                    .foregroundStyle(SalonTheme.stone)
                                Spacer()
                                Text(
                                    store.isLotteryReadyToSettle
                                        ? "READY TO SETTLE"
                                        : String(format: "%dd %02dh %02dm", roundCd.days, roundCd.hours, roundCd.minutes)
                                )
                                .font(SalonTheme.mono(11, weight: .semibold))
                                .foregroundStyle(store.isLotteryReadyToSettle ? SalonTheme.emeraldAccent : SalonTheme.ivory)
                            }
                        }
                        .padding(18)
                    }
                }
                .buttonStyle(.plain)

                // 2. Zoo Derby Card (Distinct Racetrack Slate & Brass Style)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.18)) {
                        activeGame = .derby
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            HStack(spacing: 8) {
                                Image(systemName: "flag.checkered")
                                    .font(.system(size: 14))
                                    .foregroundStyle(SalonTheme.goldLight)
                                Text("ZOO DERBY")
                                    .font(SalonTheme.smallCaps(11, weight: .bold))
                                    .tracking(1.8)
                                    .foregroundStyle(SalonTheme.goldLight)
                            }
                            Spacer()
                            Text("15M · 6 RUNNERS")
                                .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                                .tracking(1.2)
                                .foregroundStyle(SalonTheme.stone)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(SalonTheme.obsidian, in: Capsule())
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(SalonTheme.gold.opacity(0.8))
                        }

                        // Silk color bar preview
                        HStack(spacing: 6) {
                            ForEach(0 ..< 6, id: \.self) { idx in
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(ZooDerbyView.silkColor(for: UInt8(idx)))
                                    .frame(height: 6)
                            }
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(ZooFormat.erth(race.totalPoolValue))
                                .font(SalonTheme.mono(28, weight: .bold))
                                .foregroundStyle(SalonTheme.ivory)
                            Text("ANML POOL")
                                .font(SalonTheme.smallCaps(10, weight: .semibold))
                                .tracking(1.4)
                                .foregroundStyle(SalonTheme.gold)
                        }

                        Rectangle()
                            .fill(SalonTheme.obsidianHairline)
                            .frame(height: 0.7)

                        HStack {
                            Text("RACE \(String(format: "%02d", race.race_id)) · 0.25 ANML BASE")
                                .font(SalonTheme.mono(10.5))
                                .foregroundStyle(SalonTheme.stone)
                            Spacer()
                            Text(
                                store.isDerbyReadyToSettle
                                    ? "READY TO SETTLE"
                                    : store.isDerbyInLockdown
                                        ? "AT THE POST"
                                        : String(format: "%02d:%02d", raceCd.minutes + raceCd.hours * 60, raceCd.seconds)
                            )
                            .font(SalonTheme.mono(11, weight: .semibold))
                            .foregroundStyle(
                                store.isDerbyReadyToSettle
                                    ? SalonTheme.emeraldAccent
                                    : store.isDerbyInLockdown
                                        ? SalonTheme.oxbloodBright
                                        : SalonTheme.ivory
                            )
                        }
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.08, green: 0.08, blue: 0.09))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(SalonTheme.gold.opacity(0.5), lineWidth: 0.9)
                    )
                }
                .buttonStyle(.plain)

                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .refreshable { await store.refresh() }
    }
}

// MARK: - Zoo Derby Racetrack & Vintage Tote Board

struct ZooDerbyView: View {
    @Environment(CasinoStore.self) private var store

    // Distinct luxury jockey silk colors per post position (1..6).
    static func silkColor(for lane: UInt8) -> Color {
        switch lane {
        case 0: Color(red: 0.78, green: 0.22, blue: 0.24) // Crimson
        case 1: Color(red: 0.18, green: 0.56, blue: 0.42) // Turf Emerald
        case 2: Color(red: 0.24, green: 0.44, blue: 0.76) // Royal Sapphire
        case 3: Color(red: 0.83, green: 0.65, blue: 0.28) // Ascot Gold
        case 4: Color(red: 0.56, green: 0.34, blue: 0.72) // Imperial Plum
        default: Color(red: 0.86, green: 0.84, blue: 0.78) // Ivory Silk
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                if let banner = store.bannerMessage {
                    bannerView(banner)
                }

                toteBoard
                racetrackLanes
                raceActionFooter

                if !store.recentDerbyRaces.isEmpty {
                    photoFinishHistory
                }

                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
        }
        .refreshable { await store.refresh() }
    }

    private func bannerView(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "flag.checkered")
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

    // MARK: - Vintage Brass & Slate Racetrack Tote Board

    private var toteBoard: some View {
        let race = store.currentDerby
        let cd = ZooFormat.countdown(until: race.ends_at, now: store.nowUnix)
        let lockRem = race.ends_at > store.nowUnix + CasinoStore.bettingLockWindowSeconds
            ? Int(race.ends_at - CasinoStore.bettingLockWindowSeconds - store.nowUnix)
            : 0

        return VStack(spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    Circle()
                        .fill(
                            store.isDerbyReadyToSettle
                                ? SalonTheme.emeraldAccent
                                : store.isDerbyInLockdown
                                    ? SalonTheme.oxbloodBright
                                    : SalonTheme.goldLight
                        )
                        .frame(width: 7, height: 7)
                    Text("RACE \(String(format: "%02d", race.race_id))")
                        .font(SalonTheme.mono(12, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(SalonTheme.goldLight)
                }
                Spacer()
                Text(
                    store.isDerbyReadyToSettle
                        ? "OFFICIAL · SETTLE"
                        : store.isDerbyInLockdown
                            ? "AT THE POST"
                            : "WAGERING OPEN"
                )
                .font(SalonTheme.smallCaps(9, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(
                    store.isDerbyReadyToSettle
                        ? SalonTheme.emeraldAccent
                        : store.isDerbyInLockdown
                            ? SalonTheme.oxbloodBright
                            : SalonTheme.ivory
                )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Color(red: 0.10, green: 0.09, blue: 0.08))

            Rectangle()
                .fill(SalonTheme.gold.opacity(0.45))
                .frame(height: 1)

            HStack(spacing: 0) {
                toteCell(
                    label: "WIN POOL",
                    value: "\(ZooFormat.erth(race.totalPoolValue)) ANML",
                    highlight: SalonTheme.goldLight
                )

                Rectangle()
                    .fill(SalonTheme.obsidianHairline)
                    .frame(width: 1, height: 42)

                toteCell(
                    label: store.isDerbyReadyToSettle
                        ? "STATUS"
                        : store.isDerbyInLockdown
                            ? "START IN"
                            : "BET CUTOFF",
                    value: store.isDerbyReadyToSettle
                        ? "00:00"
                        : store.isDerbyInLockdown
                            ? String(format: "00:%02d", cd.seconds)
                            : String(format: "%02d:%02d", lockRem / 60, lockRem % 60),
                    highlight: store.isDerbyInLockdown ? SalonTheme.oxbloodBright : SalonTheme.ivory
                )

                Rectangle()
                    .fill(SalonTheme.obsidianHairline)
                    .frame(width: 1, height: 42)

                toteCell(
                    label: "ENTRIES",
                    value: "\(race.total_bets) · \(race.unique_humans)H",
                    highlight: SalonTheme.ivory
                )
            }
            .padding(.vertical, 14)
            .background(Color(red: 0.05, green: 0.05, blue: 0.06))

            if race.rolloverValue > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10))
                    Text("CARRYOVER +\(ZooFormat.erth(race.rolloverValue)) ANML IN POOL")
                        .font(SalonTheme.smallCaps(9, weight: .bold))
                        .tracking(1.3)
                }
                .foregroundStyle(SalonTheme.emeraldAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(SalonTheme.emeraldAccent.opacity(0.1))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(SalonTheme.gold.opacity(0.55), lineWidth: 1.0)
        )
    }

    private func toteCell(label: String, value: String, highlight: Color) -> some View {
        VStack(spacing: 4) {
            Text(label)
                .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(SalonTheme.ash)
            Text(value)
                .font(SalonTheme.mono(13.5, weight: .bold))
                .foregroundStyle(highlight)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
    }

    // MARK: - 6-Lane Turf Track (Starting Gate -> Checkered Finish Post)

    private var racetrackLanes: some View {
        let race = store.currentDerby
        let total = max(1, race.totalPoolValue)

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("STARTING GATE · 6 RUNNERS")
                    .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("ODDS")
                    .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(SalonTheme.ash)
            }

            VStack(spacing: 0) {
                ForEach(race.lanes) { lane in
                    let selected = store.selectedDerbyLane == lane.lane
                    let silk = Self.silkColor(for: lane.lane)
                    let share = race.totalPoolValue > 0 ? Double(lane.poolValue) / Double(total) : 0.0
                    let myCount = store.myDerbyBets.filter { $0.lane == lane.lane }.count

                    Button {
                        guard store.isDerbyBettingOpen else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.selectedDerbyLane = lane.lane
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(silk)
                                    .frame(width: 28, height: 28)
                                Text("\(lane.lane + 1)")
                                    .font(SalonTheme.mono(13, weight: .bold))
                                    .foregroundStyle(lane.lane == 5 ? SalonTheme.obsidian : Color.white)
                            }

                            VStack(alignment: .leading, spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(lane.name.uppercased())
                                        .font(SalonTheme.smallCaps(11, weight: .bold))
                                        .tracking(1.4)
                                        .foregroundStyle(selected ? SalonTheme.goldLight : SalonTheme.ivory)
                                    if myCount > 0 {
                                        Text("×\(myCount)")
                                            .font(SalonTheme.mono(9.5, weight: .bold))
                                            .foregroundStyle(SalonTheme.emeraldAccent)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(SalonTheme.emeraldAccent.opacity(0.16), in: Capsule())
                                    }
                                    Spacer()
                                    Text("\(ZooFormat.erth(lane.poolValue)) ANML")
                                        .font(SalonTheme.mono(10.5))
                                        .foregroundStyle(SalonTheme.stone)
                                }

                                GeometryReader { geo in
                                    let runnerX = max(12, min(geo.size.width - 14, 12 + (geo.size.width - 26) * share))
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(Color(red: 0.07, green: 0.14, blue: 0.10))
                                        RoundedRectangle(cornerRadius: 3)
                                            .fill(silk.opacity(0.55))
                                            .frame(width: runnerX)
                                        Rectangle()
                                            .fill(SalonTheme.ivory.opacity(0.5))
                                            .frame(width: 2)
                                            .offset(x: geo.size.width - 4)
                                        Circle()
                                            .fill(silk)
                                            .overlay(Circle().stroke(Color.white.opacity(0.8), lineWidth: 1))
                                            .frame(width: 9, height: 9)
                                            .offset(x: runnerX - 5)
                                    }
                                }
                                .frame(height: 8)
                            }

                            Text(race.multiplierText(for: lane))
                                .font(SalonTheme.mono(12.5, weight: .bold))
                                .foregroundStyle(selected ? SalonTheme.goldLight : SalonTheme.emeraldAccent)
                                .frame(width: 52, alignment: .trailing)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(
                            selected && store.isDerbyBettingOpen
                                ? SalonTheme.gold.opacity(0.11)
                                : Color.clear
                        )
                    }
                    .buttonStyle(.plain)

                    if lane.lane < 5 {
                        Rectangle()
                            .fill(SalonTheme.obsidianHairline)
                            .frame(height: 0.6)
                            .padding(.leading, 52)
                    }
                }
            }
            .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
            )
        }
    }

    // MARK: - Strict 3-Phase Action Control (Open -> Post-Time Lock -> Settle)

    private var raceActionFooter: some View {
        let race = store.currentDerby
        let selected = race.lanes.first(where: { $0.lane == store.selectedDerbyLane }) ?? race.lanes[0]
        let betIdx = store.nextDerbyBetIndex
        let price = store.nextDerbyPriceUanml
        let burnPct = betIdx == 1 ? 10 : 15

        return Group {
            if store.isDerbyReadyToSettle {
                SalonGoldButton(
                    title: store.isSettlingDerby
                        ? "Fetching drand & Settling…"
                        : "Settle Race #\(race.race_id)"
                ) {
                    Task { await store.settleDerbyRace() }
                }
            } else if store.isDerbyInLockdown {
                let cd = ZooFormat.countdown(until: race.ends_at, now: store.nowUnix)
                HStack(spacing: 8) {
                    Image(systemName: "flag.checkered")
                        .font(.system(size: 13))
                        .foregroundStyle(SalonTheme.oxbloodBright)
                    Text(String(format: "AT THE POST · WAGERING CLOSED (%02ds)", cd.seconds))
                        .font(SalonTheme.smallCaps(10.5, weight: .bold))
                        .tracking(1.3)
                        .foregroundStyle(SalonTheme.ivory)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(SalonTheme.oxbloodBright.opacity(0.6), lineWidth: 0.9)
                )
            } else {
                SalonGoldButton(
                    title: store.wallet == nil
                        ? "Connect Earth Wallet"
                        : "Wager #\(betIdx) · Post \(selected.lane + 1) \(selected.name) · \(ZooFormat.erth(price)) ANML (\(burnPct)% burn)"
                ) {
                    store.placeDerbyBet(lane: selected.lane)
                }
            }
        }
    }

    // MARK: - Photo Finish Results

    private var photoFinishHistory: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("PHOTO FINISHES")
                .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                .tracking(1.8)
                .foregroundStyle(SalonTheme.gold)

            ForEach(store.recentDerbyRaces.prefix(5)) { r in
                let winIdx = r.winning_lane ?? 0
                let winName = r.lanes.first(where: { $0.lane == winIdx })?.name ?? "—"
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(Self.silkColor(for: winIdx))
                            .frame(width: 22, height: 22)
                        Text("\(winIdx + 1)")
                            .font(SalonTheme.mono(11, weight: .bold))
                            .foregroundStyle(winIdx == 5 ? SalonTheme.obsidian : Color.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Race #\(r.race_id) · \(winName)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(SalonTheme.ivory)
                        Text("drand #\(r.target_drand_round)\(r.rolled_over ? " · Carryover" : "")")
                            .font(SalonTheme.mono(10))
                            .foregroundStyle(SalonTheme.ash)
                    }
                    Spacer()
                    Text("\(ZooFormat.erth(r.totalPoolValue)) ANML")
                        .font(SalonTheme.tabular(12, weight: .semibold))
                        .foregroundStyle(SalonTheme.goldLight)
                }
                .padding(12)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(SalonTheme.obsidianHairline, lineWidth: 0.7)
                )
            }
        }
    }
}
