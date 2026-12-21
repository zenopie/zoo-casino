import SwiftUI

/// Patronage — Caretaker Fund ADDRESS Option screen.
///
/// Explains how Earth's free, anonymous 1-human-1-vote Caretaker stream
/// (1 ERTH/sec = 604,800 ERTH/week) feeds the Zoo Casino jackpot directly,
/// and provides a 1-tap deep link straight into Earth Wallet's Caretaker voting screen.
struct PatronageScreen: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Text("PATRONAGE")
                            .font(SalonTheme.displaySerif(22, weight: .semibold))
                            .tracking(2.4)
                            .foregroundStyle(SalonTheme.goldMetallic)
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(SalonTheme.stone)
                                .padding(8)
                        }
                    }

                    // Hero Caretaker Card
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(SalonTheme.baizeGradient)
                        ArtDecoFrame(cornerInset: 12, borderOpacity: 0.55)
                            .padding(7)

                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("CARETAKER SHARE")
                                    .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                                    .tracking(1.8)
                                    .foregroundStyle(SalonTheme.gold)
                                Spacer()
                                if let optID = store.ledgerStats.caretaker_option_id ?? store.config.caretakerOptionID {
                                    Text("OPTION #\(optID)")
                                        .font(SalonTheme.mono(11, weight: .semibold))
                                        .foregroundStyle(SalonTheme.goldLight)
                                }
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(String(format: "%.1f%%", store.caretakerSharePercent))
                                    .font(SalonTheme.displaySerif(40, weight: .medium))
                                    .foregroundStyle(SalonTheme.goldMetallic)
                                Text("of votes")
                                    .font(.system(size: 13))
                                    .foregroundStyle(SalonTheme.ivory.opacity(0.8))
                            }

                            SalonDivider()

                            HStack {
                                statCol("THIS ROUND", "\(ZooFormat.anml(store.currentRound.caretakerInflowValue)) ANML")
                                Spacer()
                                statCol("LIFETIME", "\(ZooFormat.anml(store.ledgerStats.totalCaretakerValue)) ANML")
                            }
                        }
                        .padding(20)
                    }

                    // Pending Caretaker Rewards Card (Claims & Swaps to ANML in one tx)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("PENDING REWARDS")
                                .font(SalonTheme.smallCaps(10, weight: .semibold))
                                .tracking(1.8)
                                .foregroundStyle(SalonTheme.gold)
                            Spacer()
                            Text("80% JACKPOT · 20% MINIS")
                                .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                                .tracking(1.2)
                                .foregroundStyle(SalonTheme.stone)
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\(ZooFormat.erth(store.pendingCaretakerUerth)) ERTH")
                                .font(SalonTheme.displaySerif(26, weight: .semibold))
                                .foregroundStyle(SalonTheme.ivory)
                            if let estAnml = store.pendingCaretakerAnmlEstimate {
                                Text(String(format: "≈ %.2f ANML", estAnml))
                                    .font(SalonTheme.tabular(12, weight: .semibold))
                                    .foregroundStyle(SalonTheme.goldLight)
                            }
                        }

                        Button {
                            store.claimPendingCaretakerRewards()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("CLAIM PENDING REWARDS")
                                    .font(SalonTheme.smallCaps(11, weight: .bold))
                                    .tracking(1.6)
                            }
                            .foregroundStyle(SalonTheme.goldLight)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(SalonTheme.baizeDeep.opacity(0.55))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(SalonTheme.gold.opacity(0.65), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(18)
                    .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(SalonTheme.goldDim.opacity(0.55), lineWidth: 0.7)
                    )

                    SalonGoldButton(
                        title: "Vote in Earth Wallet"
                    ) {
                        store.openCaretakerVoteInWallet()
                    }

                    Spacer(minLength: 28)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
            }
            .refreshable {
                await store.refresh()
            }
        }
    }

    private func statCol(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(SalonTheme.stone)
            Text(value)
                .font(SalonTheme.tabular(14, weight: .semibold))
                .foregroundStyle(SalonTheme.ivory)
        }
    }
}
