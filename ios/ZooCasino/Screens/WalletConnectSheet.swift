import SwiftUI

/// Wallet connection sheet for linking Earth Wallet via `earthwallet://v1/connect`
/// or entering Salon Preview with a demo handle on Simulator.
struct WalletConnectSheet: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var demoHandle: String = "aurelia"

    var body: some View {
        ZStack {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("EARTH WALLET")
                        .font(SalonTheme.displaySerif(20, weight: .semibold))
                        .tracking(2.2)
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

                if let wallet = store.wallet {
                    connectedView(wallet)
                } else {
                    disconnectedView
                }

                Spacer()
            }
            .padding(24)
        }
    }

    private func connectedView(_ wallet: WalletSession) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(wallet.displayHandle)
                        .font(SalonTheme.displaySerif(24, weight: .semibold))
                        .foregroundStyle(SalonTheme.ivory)
                    Spacer()
                    Text(wallet.isSandboxDemo ? "PREVIEW SESSION" : "EARTH WALLET")
                        .font(SalonTheme.smallCaps(9, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(SalonTheme.emeraldAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(SalonTheme.emeraldAccent.opacity(0.14), in: Capsule())
                }

                SalonDivider()

                balanceRow("Public ERTH", "\(ZooFormat.erth(wallet.publicErthUerth)) ERTH")
                balanceRow("Shielded ERTH", "\(ZooFormat.erth(wallet.shieldedErthUerth)) ERTH")
                balanceRow("Shielded ANML", "\(ZooFormat.anml(wallet.shieldedAnmlUanml)) ANML")
            }
            .padding(18)
            .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(SalonTheme.goldDim.opacity(0.6), lineWidth: 0.7)
            )

            if !wallet.isSandboxDemo {
                SalonOutlineButton(title: "Refresh Session from Earth Wallet", icon: "arrow.clockwise") {
                    store.connector.open(store.connector.makeConnectURL())
                }
            }

            SalonOutlineButton(title: "Disconnect Wallet", icon: "rectangle.portrait.and.arrow.right") {
                store.disconnectWallet()
                dismiss()
            }
        }
    }

    private var disconnectedView: some View {
        VStack(alignment: .leading, spacing: 18) {
            SalonGoldButton(
                title: "Connect Earth Wallet"
            ) {
                store.connector.open(store.connector.makeConnectURL())
            }

            SalonDivider()

            VStack(alignment: .leading, spacing: 10) {
                Text("PREVIEW MODE")
                    .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                    .tracking(1.6)
                    .foregroundStyle(SalonTheme.gold)

                TextField("Handle", text: $demoHandle)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(SalonTheme.mono(13))
                    .foregroundStyle(SalonTheme.ivory)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(SalonTheme.obsidian, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
                    )

                SalonOutlineButton(title: "Preview as @\(demoHandle)", icon: "sparkles") {
                    store.connectSandboxDemo(handle: demoHandle)
                    dismiss()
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

    private func balanceRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12.5))
                .foregroundStyle(SalonTheme.stone)
            Spacer()
            Text(value)
                .font(SalonTheme.tabular(13, weight: .semibold))
                .foregroundStyle(SalonTheme.ivory)
        }
    }
}
