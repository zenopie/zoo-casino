import SwiftUI

enum ZooTab: String, CaseIterable {
    case salon, vault

    var label: String {
        switch self {
        case .salon: "Salon"
        case .vault: "Vault"
        }
    }

    var icon: String {
        switch self {
        case .salon: "crown"
        case .vault: "ticket"
        }
    }
}

enum ZooMenuSheet: String, Identifiable {
    case patronage, ledger
    var id: String { rawValue }
}

struct RootTabView: View {
    @Environment(CasinoStore.self) private var store
    @State private var selectedTab: ZooTab = .salon
    @State private var activeMenuSheet: ZooMenuSheet?

    var body: some View {
        ZStack(alignment: .bottom) {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                Group {
                    switch selectedTab {
                    case .salon: SalonScreen()
                    case .vault: VaultScreen()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                customTabBar
            }
        }
        .task {
            await store.refresh()
        }
        .sheet(item: $activeMenuSheet) { destination in
            Group {
                switch destination {
                case .patronage: PatronageScreen()
                case .ledger: LedgerScreen()
                }
            }
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(
            get: { store.showConnectSheet },
            set: { store.showConnectSheet = $0 }
        )) {
            WalletConnectSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: Binding(
            get: { store.acquiredReveal },
            set: { store.acquiredReveal = $0 }
        )) { event in
            TicketAcquiredSheet(event: event) {
                store.acquiredReveal = nil
            }
        }
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            Image("ZooLogo")
                .resizable()
                .renderingMode(.template)
                .aspectRatio(contentMode: .fit)
                .frame(width: 28, height: 28)
                .foregroundStyle(SalonTheme.goldMetallic)

            VStack(alignment: .leading, spacing: 1) {
                Text("ZOO CASINO")
                    .font(SalonTheme.displaySerif(18, weight: .semibold))
                    .tracking(2.6)
                    .foregroundStyle(SalonTheme.goldMetallic)
                    .lineLimit(1)
                if store.isPreviewMode {
                    Text("PREVIEW")
                        .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                        .tracking(1.6)
                        .foregroundStyle(SalonTheme.stone)
                }
            }

            Spacer(minLength: 6)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                store.showConnectSheet = true
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(store.wallet != nil ? SalonTheme.emeraldAccent : SalonTheme.goldMuted)
                        .frame(width: 6, height: 6)
                    Text(store.wallet?.displayHandle ?? "Connect")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(SalonTheme.ivory)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(SalonTheme.obsidianElevated))
                .overlay(Capsule().stroke(SalonTheme.gold.opacity(0.4), lineWidth: 0.7))
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    activeMenuSheet = .patronage
                } label: {
                    Label("Patronage", systemImage: "heart.circle")
                }

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    activeMenuSheet = .ledger
                } label: {
                    Label("Ledger", systemImage: "flame")
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(SalonTheme.goldLight)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(SalonTheme.obsidianElevated))
                    .overlay(Circle().stroke(SalonTheme.gold.opacity(0.4), lineWidth: 0.7))
            }
            .accessibilityLabel("Menu")
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var customTabBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(SalonTheme.goldRule)
                .frame(height: 0.6)

            HStack(spacing: 0) {
                ForEach(ZooTab.allCases, id: \.self) { tab in
                    let active = selectedTab == tab
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: active ? "\(tab.icon).fill" : tab.icon)
                                .font(.system(size: 17, weight: active ? .semibold : .regular))
                                .symbolVariant(.none)
                            Text(tab.label.uppercased())
                                .font(SalonTheme.smallCaps(9, weight: active ? .bold : .medium))
                                .tracking(1.3)
                        }
                        .foregroundStyle(active ? SalonTheme.goldLight : SalonTheme.ash)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(SalonTheme.obsidian.opacity(0.96))
        }
    }
}
