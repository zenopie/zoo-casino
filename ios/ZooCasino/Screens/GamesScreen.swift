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

/// Games Lobby — clean list of Zoo Casino games (starting with Weekly Lottery).
struct GamesScreen: View {
    @Environment(CasinoStore.self) private var store
    @State private var activeGame: ZooGameKind? = nil

    var body: some View {
        if let game = activeGame {
            VStack(spacing: 0) {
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

                SalonScreen()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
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

                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .refreshable { await store.refresh() }
    }
}
