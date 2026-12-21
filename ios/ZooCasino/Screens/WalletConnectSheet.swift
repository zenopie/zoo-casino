import SwiftUI

/// Wallet connection sheet for linking Earth Wallet via `earthwallet://v1/connect?scope=fvk`
/// (with direct live shielded balance scanning via EarthView FVK) or entering Salon Preview.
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
        .task {
            await store.syncViewingKeyBalances()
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
                    Text(wallet.isSandboxDemo ? "PREVIEW SESSION" : (wallet.hasViewingKey ? "FVK LIVE" : "EARTH WALLET"))
                        .font(SalonTheme.smallCaps(9, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(SalonTheme.emeraldAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(SalonTheme.emeraldAccent.opacity(0.14), in: Capsule())
                }

                SalonDivider()

                balanceRow("Shielded ANML", "\(ZooFormat.anml(wallet.shieldedAnmlUanml)) ANML")
                balanceRow("Shielded ERTH", "\(ZooFormat.erth(wallet.shieldedErthUerth)) ERTH")

                if !wallet.isSandboxDemo {
                    HStack(spacing: 6) {
                        if store.isScanningBalance {
                            ProgressView()
                                .scaleEffect(0.7)
                                .tint(SalonTheme.goldLight)
                            Text("Scanning \(ZooConfig.chainID) shielded pool…")
                                .font(SalonTheme.mono(10))
                                .foregroundStyle(SalonTheme.stone)
                        } else if let h = wallet.lastScannedHeight, h > 0 {
                            Image(systemName: "checkmark.shield.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(SalonTheme.emeraldAccent)
                            Text("Direct FVK scan · block #\(h)")
                                .font(SalonTheme.mono(10))
                                .foregroundStyle(SalonTheme.ash)
                        } else if let err = store.lastScanError {
                            Text(err)
                                .font(SalonTheme.mono(10))
                                .foregroundStyle(SalonTheme.oxbloodBright)
                                .lineLimit(2)
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(18)
            .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(SalonTheme.goldDim.opacity(0.6), lineWidth: 0.7)
            )

            if !wallet.isSandboxDemo {
                if wallet.hasViewingKey {
                    SalonOutlineButton(
                        title: store.isScanningBalance ? "Scanning Balances…" : "Refresh Shielded Balances",
                        icon: "arrow.clockwise"
                    ) {
                        Task { await store.syncViewingKeyBalances() }
                    }
                } else {
                    SalonOutlineButton(title: "Enable Live Viewing Key (FVK)", icon: "eye") {
                        store.connector.open(store.connector.makeConnectURL())
                    }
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
