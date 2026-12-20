import SwiftUI

enum ZooGameKind: String, CaseIterable, Identifiable {
    case lottery
    var id: String { rawValue }

    var title: String {
        switch self {
        case .lottery: "Weekly Lottery"
        }
    }
}

/// Games Lobby — clean list of Zoo Casino games.
/// Tapping the Games tab in the bottom nav always returns here.
struct GamesScreen: View {
    @Environment(CasinoStore.self) private var store
    @Binding var activeGame: ZooGameKind?

    private let derbySilkColors: [Color] = [
        Color(red: 0.78, green: 0.22, blue: 0.24), // Crimson
        Color(red: 0.18, green: 0.56, blue: 0.42), // Turf Emerald
        Color(red: 0.24, green: 0.44, blue: 0.76), // Royal Sapphire
        Color(red: 0.83, green: 0.65, blue: 0.28), // Ascot Gold
        Color(red: 0.56, green: 0.34, blue: 0.72), // Imperial Plum
        Color(red: 0.86, green: 0.84, blue: 0.78), // Ivory Silk
    ]

    var body: some View {
        if activeGame == .lottery {
            SalonScreen()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            gamesLobbyList
        }
    }

    private var gamesLobbyList: some View {
        let round = store.currentRound
        let roundCd = ZooFormat.countdown(until: round.ends_at, now: store.nowUnix)

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                Text("GAMES")
                    .font(SalonTheme.displaySerif(22, weight: .semibold))
                    .tracking(2.4)
                    .foregroundStyle(SalonTheme.goldMetallic)

                // 1. Live Flagship: Weekly Lottery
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
                                        : store.isLotteryInLockdown
                                            ? "LOCKED"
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

                // 2. Coming Soon: Zoo Derby (Slate & Brass Racetrack Styling)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        HStack(spacing: 8) {
                            Image(systemName: "flag.checkered")
                                .font(.system(size: 14))
                                .foregroundStyle(SalonTheme.gold.opacity(0.75))
                            Text("ZOO DERBY")
                                .font(SalonTheme.smallCaps(11, weight: .bold))
                                .tracking(1.8)
                                .foregroundStyle(SalonTheme.ivory.opacity(0.85))
                        }
                        Spacer()
                        Text("COMING SOON")
                            .font(SalonTheme.smallCaps(8.5, weight: .bold))
                            .tracking(1.4)
                            .foregroundStyle(SalonTheme.goldLight)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(SalonTheme.gold.opacity(0.14), in: Capsule())
                            .overlay(Capsule().stroke(SalonTheme.gold.opacity(0.35), lineWidth: 0.6))
                    }

                    // 6-runner jockey silk strip
                    HStack(spacing: 6) {
                        ForEach(0 ..< derbySilkColors.count, id: \.self) { idx in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(derbySilkColors[idx].opacity(0.75))
                                .frame(height: 6)
                        }
                    }

                    HStack {
                        Text("15-MIN PARIMUTUEL RACE")
                            .font(SalonTheme.mono(10.5))
                            .foregroundStyle(SalonTheme.stone)
                        Spacer()
                        Text("6 RUNNERS · 2× LADDER")
                            .font(SalonTheme.mono(10.5))
                            .foregroundStyle(SalonTheme.ash)
                    }
                }
                .padding(18)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(red: 0.08, green: 0.08, blue: 0.09))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(SalonTheme.gold.opacity(0.32), lineWidth: 0.8)
                )
                .opacity(0.88)

                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .refreshable { await store.refresh() }
    }
}
