import SwiftUI

/// Ceremonial gold-and-velvet reveal shown after a ticket is confirmed via Earth Wallet.
struct TicketAcquiredSheet: View {
    let event: CasinoStore.AcquiredTicketEvent
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(SalonTheme.baizeGradient)
                    BaizeWeaveOverlay()
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    ArtDecoFrame(cornerInset: 14, borderOpacity: 0.75)
                        .padding(8)

                    VStack(spacing: 16) {
                        Image("ZooLogo")
                            .resizable()
                            .renderingMode(.template)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 54, height: 54)
                            .foregroundStyle(SalonTheme.goldMetallic)

                        Text("ENTRY REGISTERED")
                            .font(SalonTheme.smallCaps(10.5, weight: .semibold))
                            .tracking(2.6)
                            .foregroundStyle(SalonTheme.gold)

                        Text(
                            event.ticketCount > 1
                                ? "\(event.ticketCount) Tickets (#\(event.ticketIndex)–#\(event.ticketIndex + event.ticketCount - 1))"
                                : "Ticket #\(event.ticketIndex)"
                        )
                        .font(SalonTheme.displaySerif(event.ticketCount > 1 ? 26 : 34, weight: .semibold))
                        .foregroundStyle(SalonTheme.ivory)
                        .multilineTextAlignment(.center)

                        Text(event.paidUanml == 0 ? "Round \(event.roundID) · Free Entry" : "Round \(event.roundID) · \(ZooFormat.anml(event.paidUanml)) ANML")
                            .font(.system(size: 13.5))
                            .foregroundStyle(SalonTheme.stone)

                        SalonDivider()
                            .padding(.horizontal, 18)

                        VStack(spacing: 8) {
                            row("Paid", event.paidUanml == 0 ? "FREE" : "\(ZooFormat.anml(event.paidUanml)) ANML", accent: event.paidUanml == 0 ? SalonTheme.emeraldAccent : SalonTheme.ivory)
                            if event.burnedUanml > 0 {
                                row("ERTH Burn Swap", "\(ZooFormat.anml(event.burnedUanml)) ANML", accent: SalonTheme.oxbloodBright)
                            }
                            row("Payout", "Shielded ANML")
                            row("Tx", String(event.txHash.prefix(16)))
                        }
                        .padding(.top, 4)
                    }
                    .padding(26)
                }
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: SalonTheme.gold.opacity(0.14), radius: 24, y: 10)

                if event.isSimulated {
                    Text("Preview mode")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SalonTheme.stone)
                }

                Spacer()

                SalonGoldButton(title: "Done") {
                    onDismiss()
                }
            }
            .padding(24)
        }
    }

    private func row(_ k: String, _ v: String, accent: Color = SalonTheme.ivory) -> some View {
        HStack {
            Text(k)
                .font(.system(size: 12))
                .foregroundStyle(SalonTheme.stone)
            Spacer()
            Text(v)
                .font(SalonTheme.tabular(12.5, weight: .semibold))
                .foregroundStyle(accent)
        }
    }
}
