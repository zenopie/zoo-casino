import Foundation
import Observation
import Security
import SwiftUI

@Observable
@MainActor
final class CasinoStore {
    var config: ZooConfig = ZooConfig.load()
    var wallet: WalletSession? = WalletSession.load()

    var currentRound: RoundSnapshot = CasinoStore.makeEmptyLiveRound()
    var myTickets: [TicketRecord] = []
    var recentDraws: [RoundSnapshot] = []
    var ledgerStats: LedgerStatsPayload = CasinoStore.makeEmptyLiveLedger()

    // Zoo Derby state
    var currentDerby: DerbyRaceSnapshot = CasinoStore.makeInitialDerbyRace()
    var recentDerbyRaces: [DerbyRaceSnapshot] = []
    var myDerbyBets: [DerbyBetRecord] = []
    var selectedDerbyLane: UInt8 = 0
    var isSettlingLottery: Bool = false
    var isSettlingDerby: Bool = false

    /// Live 1-ANML ERTH price pulled from Pool 1 (`x/dex`).
    var liveOneAnmlUerth: UInt64? = nil
    var caretakerSharePercent: Double = 0.0
    var caretakerHourlyErth: Double = 0.0
    var caretakerAccumulatedUerth: UInt64 = 0

    /// Selected ticket tier being previewed on The Escalator (1-indexed).
    var previewTierIndex: Int = 1
    /// Number of sequential tickets selected to buy in a single transaction (1..max).
    var ticketQuantity: Int = 1
    var nowUnix: UInt64 = UInt64(Date().timeIntervalSince1970)
    var isRefreshing: Bool = false
    var isPreviewMode: Bool = false
    var bannerMessage: String? = nil
    var acquiredReveal: AcquiredTicketEvent? = nil
    var showConnectSheet: Bool = false

    let connector = EarthWalletConnector()

    struct AcquiredTicketEvent: Identifiable, Equatable {
        let id = UUID()
        let roundID: UInt64
        let ticketIndex: Int
        let ticketCount: Int
        let anmlMultipleBps: UInt64
        let paidUanml: UInt64
        let burnedUanml: UInt64
        let txHash: String
        let isSimulated: Bool

        var anmlLabel: String { ZooFormat.anmlMultiple(bps: anmlMultipleBps) }
    }

    init() {
        isPreviewMode = !config.isLiveContractConfigured
        startClock()
    }

    private func startClock() {
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.nowUnix = UInt64(Date().timeIntervalSince1970)
            }
        }
    }

    // MARK: - Doubling Escalator Calculations

    var ownedCount: Int { myTickets.count }
    var nextTicketIndex: Int { min(ZooBadgeSpec.totalBadges, ownedCount + 1) }

    /// Persisted all-time highest badge tier unlocked on this device (syncs upward from tickets).
    private static let highestBadgeKey = "zoo.casino.highestBadgeTier.v1"
    var storedHighestBadgeTier: Int = UserDefaults.standard.integer(forKey: "zoo.casino.highestBadgeTier.v1")

    var currentRoundBadgeTier: Int {
        let roundMax = myTickets.map { Int($0.ticket_index) }.max() ?? 0
        #if targetEnvironment(simulator)
        let simCur = UserDefaults.standard.integer(forKey: "demoCurrentTier")
        if simCur > 0 {
            return max(simCur, roundMax)
        }
        #endif
        return roundMax
    }

    var highestUnlockedBadgeTier: Int {
        let roundMax = currentRoundBadgeTier
        #if targetEnvironment(simulator)
        let simDemo = UserDefaults.standard.integer(forKey: "demoBadgeTier")
        if simDemo > 0 {
            return max(simDemo, max(roundMax, storedHighestBadgeTier))
        }
        #endif
        return max(roundMax, storedHighestBadgeTier)
    }

    func recordHighestBadgeTier(_ tier: Int) {
        if tier > storedHighestBadgeTier {
            storedHighestBadgeTier = tier
            UserDefaults.standard.set(tier, forKey: Self.highestBadgeKey)
        }
    }

    var basePriceUanml: UInt64 {
        let raw = currentRound.basePriceValue
        return raw > 0 ? raw : 1_000_000
    }

    var caretakerHourlyAnml: Double {
        guard caretakerHourlyErth > 0, let spot = liveOneAnmlUerth, spot > 0 else { return 0 }
        let erthPerAnml = Double(spot) / ZooFormat.micro
        guard erthPerAnml > 0 else { return 0 }
        return caretakerHourlyErth / erthPerAnml
    }

    var maxSelectableQuantity: Int {
        max(1, min(4, ZooBadgeSpec.totalBadges - ownedCount))
    }

    var clampedTicketQuantity: Int {
        min(max(1, ticketQuantity), maxSelectableQuantity)
    }

    /// Shows only the next 4 upcoming badges in the ticket shop (slides forward as you unlock).
    var escalatorTiers: [EscalatorTier] {
        let maxBadges = ZooBadgeSpec.totalBadges
        let start = ownedCount >= maxBadges ? max(1, maxBadges - 3) : nextTicketIndex
        let end = min(maxBadges, start + 3)
        return (start ... end).map { idx in
            let (multBps, price) = ZooFormat.steppedTier(basePriceUanml: basePriceUanml, ticketIndex: idx)
            let burnBps = idx <= 1 ? 0 : 1_000
            let burn = (price * UInt64(burnBps)) / 10_000
            return EscalatorTier(
                ticketIndex: idx,
                anmlMultipleBps: multBps,
                priceUanml: price,
                burnBps: burnBps,
                burnUanml: burn,
                owned: idx <= ownedCount,
                isNextToBuy: idx == nextTicketIndex && idx > ownedCount
            )
        }
    }

    var nextTierToBuy: EscalatorTier {
        escalatorTiers.first(where: { $0.isNextToBuy }) ?? escalatorTiers[0]
    }

    var selectedBuyTiers: [EscalatorTier] {
        let start = nextTicketIndex
        let end = min(ZooBadgeSpec.totalBadges, start + clampedTicketQuantity - 1)
        return (start ... end).map { idx in
            let (multBps, price) = ZooFormat.steppedTier(basePriceUanml: basePriceUanml, ticketIndex: idx)
            let burnBps = idx <= 1 ? 0 : 1_000
            let burn = (price * UInt64(burnBps)) / 10_000
            return EscalatorTier(
                ticketIndex: idx,
                anmlMultipleBps: multBps,
                priceUanml: price,
                burnBps: burnBps,
                burnUanml: burn,
                owned: false,
                isNextToBuy: idx == start
            )
        }
    }

    var selectedBuyTotalUanml: UInt64 {
        selectedBuyTiers.reduce(0) { $0 &+ $1.priceUanml }
    }

    var selectedBuyBurnUanml: UInt64 {
        selectedBuyTiers.reduce(0) { $0 &+ $1.burnUanml }
    }

    var previewedTier: EscalatorTier {
        escalatorTiers.first(where: { $0.ticketIndex == previewTierIndex }) ?? nextTierToBuy
    }

    // MARK: - Shared Keychain Group Silent Balance Sync

    private static let sharedKeychainGroup = "XD8VH8WKVX.network.erth.shared"
    private static let sharedKeychainService = "network.erth.shared.snapshot"
    private static let sharedKeychainAccount = "v1"

    private struct SharedEarthWalletSnapshot: Codable {
        let handle: String
        let registered: Bool
        let address: String
        let shieldedAddress: String
        let shieldedErthUerth: UInt64
        let shieldedAnmlUanml: UInt64
        let approvedSchemes: [String]
        let updatedAt: Date
    }

    /// Reads the latest shielded balances published by Earth Wallet into the shared
    /// Keychain group — zero app switching. If the user disconnected Zoo Casino inside
    /// Earth Wallet's Settings -> Connections, clears the local session.
    func syncFromSharedAppGroup() {
        guard let current = wallet, !current.isSandboxDemo else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.sharedKeychainService,
            kSecAttrAccount as String: Self.sharedKeychainAccount,
            kSecAttrAccessGroup as String: Self.sharedKeychainGroup,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let snap = try? JSONDecoder().decode(SharedEarthWalletSnapshot.self, from: data) else {
            return
        }
        guard snap.approvedSchemes.contains("zoocasino") else {
            disconnectWallet()
            return
        }
        var updated = current
        if !snap.handle.isEmpty { updated.handle = snap.handle }
        updated.registered = snap.registered
        if !snap.address.isEmpty { updated.address = snap.address }
        if !snap.shieldedAddress.isEmpty { updated.shieldedAddress = snap.shieldedAddress }
        updated.shieldedErthUerth = snap.shieldedErthUerth
        updated.shieldedAnmlUanml = snap.shieldedAnmlUanml
        if updated != current {
            wallet = updated
            updated.save()
        }
    }

    // MARK: - Refresh from Earth Network LCD

    func refresh() async {
        syncFromSharedAppGroup()
        isRefreshing = true
        defer { isRefreshing = false }

        let client = EarthLCDClient(baseURLString: config.lcdBaseURL)

        // Always try reading the real live 1-ANML spot rate from Earth DEX Pool 1!
        if let spot = await client.fetchOneAnmlInUerth() {
            liveOneAnmlUerth = spot
            if isPreviewMode {
                currentRound = Self.makePreviewRound(
                    existingTickets: myTickets,
                    oneAnmlUerth: spot
                )
            }
        }

        if let optID = config.caretakerOptionID,
           let ct = await client.fetchCaretakerOptionShare(optionID: optID) {
            caretakerSharePercent = ct.voteSharePercent
            caretakerAccumulatedUerth = ct.accumulatedUerth
            // Caretaker issues 3,600 ERTH/hour total across all options.
            caretakerHourlyErth = 3_600.0 * (ct.voteSharePercent / 100.0)
        }

        guard config.isLiveContractConfigured else {
            isPreviewMode = true
            return
        }

        do {
            let contract = config.contractAddress.trimmingCharacters(in: .whitespacesAndNewlines)
            let round = try await client.smartQuery(
                contract: contract,
                queryObject: ["current_round": [:]],
                as: RoundSnapshot.self
            )
            let stats = try await client.smartQuery(
                contract: contract,
                queryObject: ["ledger_stats": [:]],
                as: LedgerStatsPayload.self
            )
            let draws = try await client.smartQuery(
                contract: contract,
                queryObject: ["recent_draws": ["limit": 10]],
                as: RecentDrawsPayload.self
            )

            currentRound = round
            ledgerStats = stats
            recentDraws = draws.draws
            isPreviewMode = false

            if let handle = wallet?.handle, !handle.isEmpty {
                let mine = try await client.smartQuery(
                    contract: contract,
                    queryObject: ["human_tickets": ["handle": handle]],
                    as: HumanTicketsPayload.self
                )
                myTickets = mine.tickets
                if let maxIdx = mine.tickets.map({ Int($0.ticket_index) }).max() {
                    recordHighestBadgeTier(maxIdx)
                }
                previewTierIndex = nextTicketIndex
            }

            // Load live Zoo Derby state once v2 contract is deployed (gracefully keep local Derby otherwise)
            if let derby = try? await client.smartQuery(
                contract: contract,
                queryObject: ["current_derby": [:]],
                as: DerbyRaceSnapshot.self
            ) {
                currentDerby = derby
                if let recent = try? await client.smartQuery(
                    contract: contract,
                    queryObject: ["recent_derby_races": ["limit": 8]],
                    as: RecentDerbyPayload.self
                ) {
                    recentDerbyRaces = recent.races
                }
                if let handle = wallet?.handle, !handle.isEmpty,
                   let bets = try? await client.smartQuery(
                    contract: contract,
                    queryObject: ["human_derby_bets": ["handle": handle]],
                    as: HumanDerbyBetsPayload.self
                   ) {
                    myDerbyBets = bets.bets
                }
            }
        } catch {
            if config.usePreviewFallback {
                isPreviewMode = true
                currentRound = Self.makePreviewRound(
                    existingTickets: myTickets,
                    oneAnmlUerth: liveOneAnmlUerth ?? 86_651_354_645
                )
                recentDraws = Self.makePreviewPastDraws()
                ledgerStats = Self.makePreviewLedger()
                bannerMessage = "Node unreachable — preview mode."
            } else {
                bannerMessage = "Unable to load live round."
            }
        }
    }

    // MARK: - Wallet Actions

    func connectEarthWallet() {
        if connector.isEarthWalletInstalled {
            connector.open(connector.makeConnectURL())
        } else {
            showConnectSheet = true
        }
    }

    func connectSandboxDemo(handle: String = "aurelia") {
        let clean = handle.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
            .lowercased()
        let session = WalletSession(
            handle: clean.isEmpty ? "aurelia" : clean,
            registered: true,
            address: "earth1salonpreview00000000000000000000000000",
            shieldedAddress: "erthz1qy4m4lwe79wu4p4gs6vqrtdhcngph2phnll9x5t296jdd9m5z4p0gpar0j7pggynezm4thqmzr5xedpxxa9dz64g20kshh7qk2ux68rudaur8p",
            publicErthUerth: 420_000_000,
            shieldedErthUerth: 1_850_000_000,
            shieldedAnmlUanml: 24_000_000,
            isSandboxDemo: true
        )
        wallet = session
        session.save()
        showConnectSheet = false
        previewTierIndex = nextTicketIndex
    }

    func disconnectWallet() {
        wallet = nil
        WalletSession.clear()
        myTickets = []
        previewTierIndex = 1
    }

    func syncWalletBalances() {
        guard wallet?.isSandboxDemo != true else { return }
        if connector.isEarthWalletInstalled {
            connector.open(connector.makeSyncURL())
        } else {
            bannerMessage = "Install Earth Wallet to sync balances."
        }
    }

    private func applyWalletBalances(shieldedErth: UInt64?, shieldedAnml: UInt64?) {
        guard var session = wallet else { return }
        if let erth = shieldedErth { session.shieldedErthUerth = erth }
        if let anml = shieldedAnml { session.shieldedAnmlUanml = anml }
        wallet = session
        session.save()
    }

    func acquireNextTicket() {
        guard let wallet else {
            showConnectSheet = true
            return
        }
        let tiers = selectedBuyTiers
        guard let firstTier = tiers.first else { return }
        let qty = tiers.count
        let totalPaidUanml = selectedBuyTotalUanml
        let totalBurnUanml = selectedBuyBurnUanml

        if !isPreviewMode, config.isLiveContractConfigured, !wallet.isSandboxDemo {
            guard !wallet.handle.isEmpty else {
                bannerMessage = "Claim a @handle in Earth Wallet first."
                return
            }
            let url = connector.makeEnterLotteryURL(
                contract: config.contractAddress,
                roundID: currentRound.round_id,
                handle: wallet.handle,
                tier: firstTier,
                quantity: qty,
                totalAmountUanml: totalPaidUanml,
                totalBurnUanml: totalBurnUanml
            )
            connector.open(url)
            return
        }

        // Sandbox Preview Mode: simulate multi-ticket ANML purchase locally.
        let wasFirstTicket = myTickets.isEmpty
        var nextID = currentRound.total_tickets
        for tier in tiers {
            let record = TicketRecord(
                ticket_id: nextID,
                ticket_index: UInt32(tier.ticketIndex),
                anml_multiple_bps: tier.anmlMultipleBps,
                paid_uanml: String(tier.priceUanml),
                burned_anml_uanml: String(tier.burnUanml),
                entered_at: nowUnix
            )
            myTickets.append(record)
            nextID += 1
        }

        let netUanml = totalPaidUanml > totalBurnUanml ? totalPaidUanml - totalBurnUanml : 0
        let toJP = min(netUanml, (totalPaidUanml * 7_000) / 10_000)
        let toMini = netUanml - toJP
        let spotUerth = Double(liveOneAnmlUerth ?? 86_651_354_645)
        let burnedErthUerth = UInt64((Double(totalBurnUanml) / ZooFormat.micro) * spotUerth)

        currentRound = RoundSnapshot(
            round_id: currentRound.round_id,
            started_at: currentRound.started_at,
            ends_at: currentRound.ends_at,
            target_drand_round: currentRound.target_drand_round,
            base_price_uanml: currentRound.base_price_uanml,
            grand_jackpot_uanml: String(currentRound.grandJackpotValue + toJP),
            guaranteed_pool_uanml: String(currentRound.guaranteedPoolValue + toMini),
            round_burned_uerth: String(currentRound.roundBurnedValue + burnedErthUerth),
            caretaker_inflow_uanml: currentRound.caretaker_inflow_uanml,
            total_tickets: currentRound.total_tickets + UInt64(qty),
            unique_humans: currentRound.unique_humans + (wasFirstTicket ? 1 : 0),
            settled: false,
            jackpot_won: false,
            randomness_hex: nil,
            winners: []
        )
        ledgerStats = LedgerStatsPayload(
            current_round_id: ledgerStats.current_round_id,
            total_erth_burned_uerth: String(ledgerStats.totalBurnedValue + burnedErthUerth),
            total_prizes_paid_uanml: ledgerStats.total_prizes_paid_uanml,
            total_caretaker_received_uanml: ledgerStats.total_caretaker_received_uanml,
            total_tickets_sold: ledgerStats.total_tickets_sold + UInt64(qty),
            current_grand_jackpot_uanml: currentRound.grand_jackpot_uanml,
            caretaker_option_id: ledgerStats.caretaker_option_id,
            caretaker_pending_uerth: ledgerStats.caretaker_pending_uerth
        )

        var updatedWallet = wallet
        if updatedWallet.shieldedAnmlUanml >= totalPaidUanml {
            updatedWallet.shieldedAnmlUanml -= totalPaidUanml
        }
        self.wallet = updatedWallet
        updatedWallet.save()

        ticketQuantity = 1
        recordHighestBadgeTier(firstTier.ticketIndex + qty - 1)
        previewTierIndex = nextTicketIndex
        acquiredReveal = AcquiredTicketEvent(
            roundID: currentRound.round_id,
            ticketIndex: firstTier.ticketIndex,
            ticketCount: qty,
            anmlMultipleBps: firstTier.anmlMultipleBps,
            paidUanml: totalPaidUanml,
            burnedUanml: totalBurnUanml,
            txHash: "PREVIEW-\(UUID().uuidString.prefix(8).uppercased())",
            isSimulated: true
        )
    }

    var pendingCaretakerUerth: UInt64 {
        max(ledgerStats.caretakerPendingValue, caretakerAccumulatedUerth)
    }

    var pendingCaretakerAnmlEstimate: Double? {
        guard pendingCaretakerUerth > 0, let spot = liveOneAnmlUerth, spot > 0 else { return nil }
        return Double(pendingCaretakerUerth) / Double(spot)
    }

    func openCaretakerVoteInWallet() {
        let url = connector.makeVoteCaretakerURL(optionID: config.caretakerOptionID)
        if connector.isEarthWalletInstalled {
            connector.open(url)
        } else {
            bannerMessage = "Install Earth Wallet to vote."
        }
    }

    func claimPendingCaretakerRewards() {
        if !isPreviewMode, config.isLiveContractConfigured, wallet?.isSandboxDemo != true {
            let url = connector.makeSweepCaretakerURL(contract: config.contractAddress)
            if connector.isEarthWalletInstalled {
                connector.open(url)
            } else {
                bannerMessage = "Install Earth Wallet to claim rewards."
            }
            return
        }

        // Sandbox preview: sweep pending ERTH into ANML (80% Jackpot, 20% Mini Prizes).
        let pending = pendingCaretakerUerth
        guard pending > 0 else {
            bannerMessage = "No pending Caretaker rewards to claim yet."
            return
        }
        let spot = Double(liveOneAnmlUerth ?? 86_651_354_645)
        let swappedUanml = UInt64((Double(pending) / max(1.0, spot)) * ZooFormat.micro)
        let toJP = (swappedUanml * 8_000) / 10_000
        let toMini = swappedUanml - toJP
        currentRound = RoundSnapshot(
            round_id: currentRound.round_id,
            started_at: currentRound.started_at,
            ends_at: currentRound.ends_at,
            target_drand_round: currentRound.target_drand_round,
            base_price_uanml: currentRound.base_price_uanml,
            grand_jackpot_uanml: String(currentRound.grandJackpotValue + toJP),
            guaranteed_pool_uanml: String(currentRound.guaranteedPoolValue + toMini),
            round_burned_uerth: currentRound.round_burned_uerth,
            caretaker_inflow_uanml: String(currentRound.caretakerInflowValue + swappedUanml),
            total_tickets: currentRound.total_tickets,
            unique_humans: currentRound.unique_humans,
            settled: currentRound.settled,
            jackpot_won: currentRound.jackpot_won,
            randomness_hex: currentRound.randomness_hex,
            winners: currentRound.winners
        )
        ledgerStats = LedgerStatsPayload(
            current_round_id: ledgerStats.current_round_id,
            total_erth_burned_uerth: ledgerStats.total_erth_burned_uerth,
            total_prizes_paid_uanml: ledgerStats.total_prizes_paid_uanml,
            total_caretaker_received_uanml: String(ledgerStats.totalCaretakerValue + swappedUanml),
            total_tickets_sold: ledgerStats.total_tickets_sold,
            current_grand_jackpot_uanml: currentRound.grand_jackpot_uanml,
            caretaker_option_id: ledgerStats.caretaker_option_id,
            caretaker_pending_uerth: "0"
        )
        caretakerAccumulatedUerth = 0
        bannerMessage = "Claimed & swapped \(ZooFormat.anml(swappedUanml)) ANML into the prize pool."
    }

    // MARK: - Settle Lottery & Zoo Derby Actions

    static let bettingLockWindowSeconds: UInt64 = 60

    var isLotteryBettingOpen: Bool {
        !currentRound.settled && nowUnix + Self.bettingLockWindowSeconds < currentRound.ends_at
    }

    var isLotteryInLockdown: Bool {
        !currentRound.settled && !isLotteryBettingOpen && nowUnix < currentRound.ends_at
    }

    var isLotteryReadyToSettle: Bool {
        !currentRound.settled && nowUnix >= currentRound.ends_at
    }

    var isDerbyBettingOpen: Bool {
        !currentDerby.settled && nowUnix + Self.bettingLockWindowSeconds < currentDerby.ends_at
    }

    var isDerbyInLockdown: Bool {
        !currentDerby.settled && !isDerbyBettingOpen && nowUnix < currentDerby.ends_at
    }

    var isDerbyReadyToSettle: Bool {
        !currentDerby.settled && nowUnix >= currentDerby.ends_at
    }

    var nextDerbyBetIndex: Int {
        min(12, myDerbyBets.count + 1)
    }

    var nextDerbyPriceUanml: UInt64 {
        let shift = UInt64(max(0, min(11, nextDerbyBetIndex - 1)))
        return currentDerby.basePriceValue * (UInt64(1) << shift)
    }

    func settleLotteryRound() async {
        guard !isSettlingLottery else { return }
        if !isLotteryReadyToSettle {
            bannerMessage = "Round #\(currentRound.round_id) is still open until countdown finishes."
            return
        }
        isSettlingLottery = true
        defer { isSettlingLottery = false }

        let client = EarthLCDClient(baseURLString: config.lcdBaseURL)
        do {
            let sig = try await client.fetchDrandQuicknetSignature(round: currentRound.target_drand_round)
            if !isPreviewMode, config.isLiveContractConfigured, wallet?.isSandboxDemo != true {
                let url = connector.makeSettleLotteryURL(
                    contract: config.contractAddress,
                    roundID: currentRound.round_id,
                    drandRound: currentRound.target_drand_round,
                    signatureHex: sig
                )
                if !connector.open(url) {
                    bannerMessage = "Open Earth Wallet to broadcast SettleRound."
                }
            } else {
                bannerMessage = "Verified drand #\(currentRound.target_drand_round) (\(sig.prefix(10))…) — round settled."
                currentRound = Self.makeEmptyLiveRound()
            }
        } catch {
            bannerMessage = "drand beacon #\(currentRound.target_drand_round) not emitted yet (wait ~60s after close)."
        }
    }

    func placeDerbyBet(lane: UInt8) {
        guard isDerbyBettingOpen else {
            bannerMessage = "Wagering is locked — race is at the post."
            return
        }
        guard let wallet else {
            showConnectSheet = true
            return
        }
        let betIdx = nextDerbyBetIndex
        let price = nextDerbyPriceUanml
        let burnBps: UInt64 = betIdx == 1 ? 1_000 : 1_500
        let burn = (price * burnBps) / 10_000
        let net = price - burn

        if !isPreviewMode, config.isLiveContractConfigured, !wallet.isSandboxDemo, currentDerby.race_id > 0 {
            let url = connector.makeEnterDerbyURL(
                contract: config.contractAddress,
                raceID: currentDerby.race_id,
                handle: wallet.handle,
                lane: lane,
                betIndex: betIdx,
                priceUanml: price
            )
            if connector.isEarthWalletInstalled, connector.open(url) {
                return
            }
        }

        // Local sandbox / pre-v1.8.0 interactive Derby preview
        let newBet = DerbyBetRecord(
            bet_id: currentDerby.total_bets,
            bet_index: UInt32(betIdx),
            lane: lane,
            paid_uanml: String(price),
            net_stake_uanml: String(net),
            entered_at: nowUnix
        )
        myDerbyBets.append(newBet)
        let updatedLanes = currentDerby.lanes.map { item -> DerbyLaneView in
            guard item.lane == lane else { return item }
            return DerbyLaneView(
                lane: item.lane,
                name: item.name,
                pool_uanml: String(item.poolValue + net),
                bet_count: item.bet_count + 1
            )
        }
        currentDerby = DerbyRaceSnapshot(
            race_id: currentDerby.race_id,
            started_at: currentDerby.started_at,
            ends_at: currentDerby.ends_at,
            target_drand_round: currentDerby.target_drand_round,
            base_price_uanml: currentDerby.base_price_uanml,
            total_pool_uanml: String(currentDerby.totalPoolValue + net),
            rollover_in_uanml: currentDerby.rollover_in_uanml,
            total_bets: currentDerby.total_bets + 1,
            unique_humans: currentDerby.unique_humans + (myDerbyBets.count == 1 ? 1 : 0),
            lanes: updatedLanes,
            settled: false,
            winning_lane: nil,
            rolled_over: false,
            randomness_hex: nil
        )
        let laneName = updatedLanes.first(where: { $0.lane == lane })?.name ?? "Lane \(lane)"
        bannerMessage = "Placed Bet #\(betIdx) (\(ZooFormat.anml(price)) ANML) on \(laneName)."
    }

    func settleDerbyRace() async {
        guard !isSettlingDerby else { return }
        isSettlingDerby = true
        defer { isSettlingDerby = false }

        let client = EarthLCDClient(baseURLString: config.lcdBaseURL)
        let targetRound = currentDerby.target_drand_round

        if !isPreviewMode, config.isLiveContractConfigured, wallet?.isSandboxDemo != true, isDerbyReadyToSettle {
            do {
                let sig = try await client.fetchDrandQuicknetSignature(round: targetRound)
                let url = connector.makeSettleDerbyURL(
                    contract: config.contractAddress,
                    raceID: currentDerby.race_id,
                    drandRound: targetRound,
                    signatureHex: sig
                )
                if connector.open(url) { return }
            } catch {
                bannerMessage = "drand beacon #\(targetRound) not ready yet."
                return
            }
        }

        // Local settle preview (or when user triggers Deal in sandbox)
        let seedHex = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let winLane: UInt8 = {
            if let data = FairnessVerifier.hexToData(seedHex) {
                return UInt8(FairnessVerifier.deriveUniformUInt64(
                    seed: data,
                    label: "zoo-derby-winner",
                    counter: currentDerby.race_id,
                    bound: 6
                ))
            }
            return 0
        }()
        let winPool = currentDerby.lanes.first(where: { $0.lane == winLane })?.poolValue ?? 0
        let rollover: UInt64 = winPool == 0 ? currentDerby.totalPoolValue : 0
        let settledRace = DerbyRaceSnapshot(
            race_id: currentDerby.race_id,
            started_at: currentDerby.started_at,
            ends_at: currentDerby.ends_at,
            target_drand_round: currentDerby.target_drand_round,
            base_price_uanml: currentDerby.base_price_uanml,
            total_pool_uanml: currentDerby.total_pool_uanml,
            rollover_in_uanml: currentDerby.rollover_in_uanml,
            total_bets: currentDerby.total_bets,
            unique_humans: currentDerby.unique_humans,
            lanes: currentDerby.lanes,
            settled: true,
            winning_lane: winLane,
            rolled_over: rollover > 0,
            randomness_hex: seedHex
        )
        recentDerbyRaces.insert(settledRace, at: 0)
        myDerbyBets = []
        let winName = settledRace.lanes.first(where: { $0.lane == winLane })?.name ?? "Lane \(winLane)"
        bannerMessage = "Race #\(settledRace.race_id) settled — \(winName) won!\(rollover > 0 ? " Pot rolled over." : "")"
        currentDerby = Self.makeInitialDerbyRace(raceID: settledRace.race_id + 1, rolloverUanml: rollover)
    }

    static func makeInitialDerbyRace(raceID: UInt64 = 1, rolloverUanml: UInt64 = 0) -> DerbyRaceSnapshot {
        let now = UInt64(Date().timeIntervalSince1970)
        let ends = now + 900
        let names = ["Lion", "Viper", "Owl", "Stag", "Whale", "Falcon"]
        let lanes = names.enumerated().map { idx, name in
            DerbyLaneView(lane: UInt8(idx), name: name, pool_uanml: "0", bet_count: 0)
        }
        return DerbyRaceSnapshot(
            race_id: raceID,
            started_at: now,
            ends_at: ends,
            target_drand_round: ((ends + 60) - 1_692_803_367) / 3 + 1,
            base_price_uanml: "250000",
            total_pool_uanml: String(rolloverUanml),
            rollover_in_uanml: String(rolloverUanml),
            total_bets: 0,
            unique_humans: 0,
            lanes: lanes,
            settled: false,
            winning_lane: nil,
            rolled_over: false,
            randomness_hex: nil
        )
    }

    func handleIncomingURL(_ url: URL) {
        guard let result = connector.handleCallback(url) else { return }
        switch result {
        case let .connected(session):
            wallet = session
            session.save()
            showConnectSheet = false
            bannerMessage = nil
            Task { await refresh() }

        case let .synced(session):
            wallet = session
            session.save()
            bannerMessage = nil
            Task { await refresh() }

        case .revoked:
            disconnectWallet()
            bannerMessage = "Disconnected in Earth Wallet."

        case let .ticketSubmitted(txHash, roundID, ticketIndex, erth, anml):
            applyWalletBalances(shieldedErth: erth, shieldedAnml: anml)
            let tier = escalatorTiers.first(where: { $0.ticketIndex == ticketIndex }) ?? nextTierToBuy
            let qty = clampedTicketQuantity
            recordHighestBadgeTier(ticketIndex + max(0, qty - 1))
            acquiredReveal = AcquiredTicketEvent(
                roundID: roundID,
                ticketIndex: ticketIndex,
                ticketCount: qty,
                anmlMultipleBps: tier.anmlMultipleBps,
                paidUanml: selectedBuyTotalUanml,
                burnedUanml: selectedBuyBurnUanml,
                txHash: txHash,
                isSimulated: false
            )
            ticketQuantity = 1
            Task { await refresh() }

        case let .contractExecuted(action, txHash, erth, anml):
            applyWalletBalances(shieldedErth: erth, shieldedAnml: anml)
            bannerMessage = "\(action.replacingOccurrences(of: "_", with: " ").capitalized) sent (\(txHash.prefix(10))…)."
            Task { await refresh() }

        case .cancelled:
            bannerMessage = "Cancelled in Earth Wallet."

        case let .error(message):
            bannerMessage = message
        }
    }

    func saveConfig(_ newConfig: ZooConfig) {
        config = newConfig
        config.save()
        isPreviewMode = !config.isLiveContractConfigured
        Task { await refresh() }
    }

    // MARK: - Empty Live Defaults & Optional Preview Data

    private static func makeEmptyLiveRound() -> RoundSnapshot {
        let now = UInt64(Date().timeIntervalSince1970)
        return RoundSnapshot(
            round_id: 1,
            started_at: now,
            ends_at: now,
            target_drand_round: 0,
            base_price_uanml: "1000000",
            grand_jackpot_uanml: "0",
            guaranteed_pool_uanml: "0",
            round_burned_uerth: "0",
            caretaker_inflow_uanml: "0",
            total_tickets: 0,
            unique_humans: 0,
            settled: false,
            jackpot_won: false,
            randomness_hex: nil,
            winners: []
        )
    }

    private static func makeEmptyLiveLedger() -> LedgerStatsPayload {
        LedgerStatsPayload(
            current_round_id: 1,
            total_erth_burned_uerth: "0",
            total_prizes_paid_uanml: "0",
            total_caretaker_received_uanml: "0",
            total_tickets_sold: 0,
            current_grand_jackpot_uanml: "0",
            caretaker_option_id: 2,
            caretaker_pending_uerth: "0"
        )
    }

    private static func makePreviewRound(
        existingTickets: [TicketRecord] = [],
        oneAnmlUerth: UInt64 = 86_651_354_645
    ) -> RoundSnapshot {
        let now = UInt64(Date().timeIntervalSince1970)
        let ends = now + 4 * 86_400 + 11 * 3_600 + 32 * 60
        let extraPaid = existingTickets.reduce(UInt64(0)) { $0 + $1.paidValue }
        let extraBurnAnml = existingTickets.reduce(UInt64(0)) { $0 + $1.burnedValue }
        let extraNet = extraPaid > extraBurnAnml ? extraPaid - extraBurnAnml : 0
        let extraJP = min(extraNet, (extraPaid * 7_000) / 10_000)
        let extraMini = extraNet - extraJP
        let extraBurnErth = UInt64((Double(extraBurnAnml) / ZooFormat.micro) * Double(oneAnmlUerth))

        return RoundSnapshot(
            round_id: 14,
            started_at: now - 2 * 86_400,
            ends_at: ends,
            target_drand_round: 21_482_900,
            base_price_uanml: "1000000",
            grand_jackpot_uanml: String(1_648_500_000 + extraJP),
            guaranteed_pool_uanml: String(284_200_000 + extraMini),
            round_burned_uerth: String(8_410_000_000 + extraBurnErth),
            caretaker_inflow_uanml: String(224_000_000),
            total_tickets: 618 + UInt64(existingTickets.count),
            unique_humans: 412 + (existingTickets.isEmpty ? 0 : 1),
            settled: false,
            jackpot_won: false,
            randomness_hex: nil,
            winners: []
        )
    }

    private static func makePreviewPastDraws() -> [RoundSnapshot] {
        let now = UInt64(Date().timeIntervalSince1970)
        return [
            RoundSnapshot(
                round_id: 13,
                started_at: now - 9 * 86_400,
                ends_at: now - 2 * 86_400,
                target_drand_round: 21_281_300,
                base_price_uanml: "1000000",
                grand_jackpot_uanml: "1366000000",
                guaranteed_pool_uanml: "244600000",
                round_burned_uerth: "7320000000",
                caretaker_inflow_uanml: "218000000",
                total_tickets: 544,
                unique_humans: 376,
                settled: true,
                jackpot_won: false,
                randomness_hex: "8a91c4e0f23b1098a77d4f22c1b09e8f11223344556677889900aabbccddeeff",
                winners: [
                    WinnerRecord(ticket_id: 214, handle: "solenne", prize_tier: "Mini Main Prize", amount_uanml: "146760000"),
                    WinnerRecord(ticket_id: 88, handle: "kieran", prize_tier: "Mini Winner", amount_uanml: "19568000"),
                    WinnerRecord(ticket_id: 401, handle: "nadia", prize_tier: "Mini Winner", amount_uanml: "19568000"),
                ]
            ),
            RoundSnapshot(
                round_id: 12,
                started_at: now - 16 * 86_400,
                ends_at: now - 9 * 86_400,
                target_drand_round: 21_079_700,
                base_price_uanml: "1000000",
                grand_jackpot_uanml: "1109000000",
                guaranteed_pool_uanml: "229000000",
                round_burned_uerth: "6890000000",
                caretaker_inflow_uanml: "203000000",
                total_tickets: 492,
                unique_humans: 341,
                settled: true,
                jackpot_won: true,
                randomness_hex: "4f72a1c90e84b312d001f8a9c4b6e2d1a0b9c8d7e6f504132231405968778695",
                winners: [
                    WinnerRecord(ticket_id: 19, handle: "matteo", prize_tier: "Grand Jackpot", amount_uanml: "1109000000"),
                    WinnerRecord(ticket_id: 311, handle: "elena", prize_tier: "Mini Main Prize", amount_uanml: "137400000"),
                ]
            ),
        ]
    }

    private static func makePreviewLedger() -> LedgerStatsPayload {
        LedgerStatsPayload(
            current_round_id: 14,
            total_erth_burned_uerth: "94280000000",
            total_prizes_paid_uanml: "7067000000",
            total_caretaker_received_uanml: "2521000000",
            total_tickets_sold: 6_842,
            current_grand_jackpot_uanml: "1648500000",
            caretaker_option_id: 2,
            caretaker_pending_uerth: "4120000000"
        )
    }
}
