import SwiftUI

enum ZooTab: String, CaseIterable {
    case games, vault

    var label: String {
        switch self {
        case .games: "Games"
        case .vault: "Vault"
        }
    }

    var icon: String {
        switch self {
        case .games: "crown"
        case .vault: "ticket"
        }
    }
}

enum ZooMenuDestination: String, Identifiable {
    case patronage, ledger
    var id: String { rawValue }
}

struct RootTabView: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: ZooTab = {
        #if targetEnvironment(simulator)
        if UserDefaults.standard.string(forKey: "demoTab") == "vault" {
            return .vault
        }
        #endif
        return .games
    }()
    @State private var activeGame: ZooGameKind? = {
        #if targetEnvironment(simulator)
        if UserDefaults.standard.string(forKey: "demoGame") == "lobby" {
            return nil
        }
        #endif
        return .lottery
    }()
    @State private var menuOpen: Bool = false

    var body: some View {
        ZStack(alignment: .bottom) {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                Group {
                    switch selectedTab {
                    case .games: GamesScreen(activeGame: $activeGame)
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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await store.refresh() }
            }
        }
        .sheet(isPresented: $menuOpen) {
            ZooMenuSheet()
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

    // Matches Earth Wallet's EarthTopBar: clean title left, borderless icons right (no circular bubble).
    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            Image("ZooLogo")
                .resizable()
                .renderingMode(.template)
                .aspectRatio(contentMode: .fit)
                .frame(width: 26, height: 26)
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
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(SalonTheme.obsidianElevated))
            }
            .buttonStyle(.plain)

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                menuOpen = true
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(SalonTheme.goldLight)
                    .frame(width: 40, height: 40)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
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
                        if tab == .games {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                activeGame = nil
                            }
                        }
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 18, weight: active ? .semibold : .regular))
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

/// Earth-Wallet-style full menu sheet (plain rows separated by hairlines, no card bubbles).
struct ZooMenuSheet: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var route: ZooMenuDestination?

    var body: some View {
        ZStack {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("MENU")
                        .font(SalonTheme.displaySerif(20, weight: .semibold))
                        .tracking(2.2)
                        .foregroundStyle(SalonTheme.goldMetallic)
                    Spacer()
                    Button("Done") {
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(SalonTheme.goldLight)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 14)

                Rectangle()
                    .fill(SalonTheme.obsidianHairline)
                    .frame(height: 0.6)

                ScrollView {
                    VStack(spacing: 0) {
                        menuRow(
                            title: "Patronage",
                            subtitle: String(format: "Caretaker Fund · %.1f%% share", store.caretakerSharePercent),
                            icon: "heart.circle"
                        ) {
                            route = .patronage
                        }

                        hairline

                        menuRow(
                            title: "Ledger & Provably Fair",
                            subtitle: "\(ZooFormat.erthWhole(store.ledgerStats.totalBurnedValue)) ERTH burned · Lottery math",
                            icon: "flame"
                        ) {
                            route = .ledger
                        }

                        hairline

                        menuRow(
                            title: "Earth Wallet",
                            subtitle: store.wallet?.displayHandle ?? "Connect wallet",
                            icon: "wallet.bifold"
                        ) {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                store.showConnectSheet = true
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }

                Text("Zoo Casino · \(ZooConfig.chainID)")
                    .font(SalonTheme.mono(11))
                    .foregroundStyle(SalonTheme.ash)
                    .padding(.vertical, 20)
            }
        }
        .sheet(item: $route) { dest in
            Group {
                switch dest {
                case .patronage: PatronageScreen()
                case .ledger: LedgerScreen()
                }
            }
            .presentationDragIndicator(.visible)
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(SalonTheme.obsidianHairline)
            .frame(height: 0.6)
            .padding(.horizontal, 16)
    }

    private func menuRow(
        title: String,
        subtitle: String,
        icon: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(SalonTheme.goldLight)
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(SalonTheme.ivory)
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(SalonTheme.stone)
                }

                Spacer()

                Text("›")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(SalonTheme.ash)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
