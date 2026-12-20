import SwiftUI

/// Patronage — Caretaker Fund ADDRESS Option screen.
///
/// Explains how Earth's free, anonymous 1-human-1-vote Caretaker stream
/// (1 ERTH/sec = 604,800 ERTH/week) feeds the Zoo Casino jackpot directly,
/// and provides a 1-tap deep link straight into Earth Wallet's Caretaker voting screen.
struct PatronageScreen: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var simulatedCaretakerPercent: Double = 5.0

    private var weeklyEmissionErth: Double { 604_800.0 } // 1 ERTH/sec * 7 days
    private var projectedWeeklyInflowErth: Double {
        weeklyEmissionErth * (simulatedCaretakerPercent / 100.0)
    }

    private var projectedWeeklyInflowAnml: Double? {
        guard let spot = store.liveOneAnmlUerth, spot > 0 else { return nil }
        let erthPerAnml = Double(spot) / ZooFormat.micro
        guard erthPerAnml > 0 else { return nil }
        return projectedWeeklyInflowErth / erthPerAnml
    }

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

                // Interactive Patronage Simulator
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("SIMULATOR")
                            .font(SalonTheme.smallCaps(10, weight: .semibold))
                            .tracking(1.8)
                            .foregroundStyle(SalonTheme.gold)
                        Spacer()
                        Text(String(format: "%.0f%%", simulatedCaretakerPercent))
                            .font(SalonTheme.tabular(12, weight: .semibold))
                            .foregroundStyle(SalonTheme.goldLight)
                    }

                    Slider(value: $simulatedCaretakerPercent, in: 1 ... 25, step: 1)
                        .tint(SalonTheme.gold)

                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("WEEKLY BOOST")
                                .font(SalonTheme.smallCaps(9, weight: .semibold))
                                .tracking(1.4)
                                .foregroundStyle(SalonTheme.ash)
                            if let anml = projectedWeeklyInflowAnml {
                                Text(String(format: "+%.1f ANML", anml))
                                    .font(SalonTheme.displaySerif(22, weight: .semibold))
                                    .foregroundStyle(SalonTheme.ivory)
                            } else {
                                Text("+\(Int(projectedWeeklyInflowErth).formatted()) ERTH")
                                    .font(SalonTheme.displaySerif(22, weight: .semibold))
                                    .foregroundStyle(SalonTheme.ivory)
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            Text("JACKPOT (80%)")
                                .font(SalonTheme.smallCaps(9, weight: .semibold))
                                .tracking(1.4)
                                .foregroundStyle(SalonTheme.ash)
                            if let anml = projectedWeeklyInflowAnml {
                                Text(String(format: "+%.1f ANML", anml * 0.8))
                                    .font(SalonTheme.tabular(15, weight: .semibold))
                                    .foregroundStyle(SalonTheme.goldLight)
                            } else {
                                Text("+\(Int(projectedWeeklyInflowErth * 0.8).formatted()) ERTH")
                                    .font(SalonTheme.tabular(15, weight: .semibold))
                                    .foregroundStyle(SalonTheme.goldLight)
                            }
                        }
                    }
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
