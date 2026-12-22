import CryptoKit
import Foundation
import Observation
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

    var isSettlingLottery: Bool = false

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
    var isScanningBalance: Bool = false
    var lastScanError: String? = nil
    var isPreviewMode: Bool = false
    var bannerMessage: String? = nil
    var acquiredReveal: AcquiredTicketEvent? = nil
    var showConnectSheet: Bool = false

    let connector = EarthWalletConnector()
    private let fvkScanner = EarthViewScanner()

    private struct PendingTierRecord: Codable {
        let ticketIndex: Int
        let anmlMultipleBps: UInt64
        let priceUanml: UInt64
        let burnUanml: UInt64
    }

    private struct PendingLotteryEntry: Codable {
        let roundID: UInt64
        let tiers: [PendingTierRecord]
        let firstTicketIndex: Int
        let firstAnmlMultipleBps: UInt64
        let quantity: Int
        let totalPaidUanml: UInt64
        let totalBurnUanml: UInt64
        let baseTicketID: UInt64
    }

    private var pendingLotteryEntry: PendingLotteryEntry?
    private static let privateTicketsStorageKey = "zoo.casino.private.tickets.v1"
    private static let pendingEntryStorageKey = "zoo.casino.pending.entry.v1"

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
        pendingLotteryEntry = Self.loadPendingEntry()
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

    // MARK: - Escalator Calculations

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

    /// Max 3 tickets per tx so 3 UltraHonk membership proofs (~59 KB JSON, ~8.5M gas)
    /// fit cleanly inside the chain's 64 KB `MaxPrivateWasmMsgBytes` and 10M `MaxPrivateWasmGas`.
    var maxSelectableQuantity: Int {
        max(1, min(3, ZooBadgeSpec.totalBadges - ownedCount))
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

    // MARK: - EarthView FVK Balance Scanning (Zero App Switching)

    /// Incrementally scans the user's shielded ANML & ERTH balances directly from the
    /// `earth-3` privacy indexer using their stored Full Viewing Key (`erthfvk1...`).
    func syncViewingKeyBalances() async {
        guard let current = wallet, !current.isSandboxDemo else { return }
        guard let rawFvk = EarthViewKeychain.load(),
              let fvk = try? EarthFullViewingKey.decode(rawFvk) else {
            return
        }
        guard !isScanningBalance else { return }
        isScanningBalance = true
        lastScanError = nil
        defer { isScanningBalance = false }

        do {
            let result = try await fvkScanner.sync(fvk: fvk, indexerBaseURL: config.indexerBaseURL)
            guard var updated = wallet, !updated.isSandboxDemo else { return }
            updated.shieldedAnmlUanml = result.shieldedAnmlUanml
            updated.shieldedErthUerth = result.shieldedErthUerth
            updated.hasViewingKey = true
            updated.lastScannedHeight = result.syncedHeight
            updated.lastScannedAt = Date()
            if updated.shieldedAddress.isEmpty {
                updated.shieldedAddress = fvk.shieldedAddress
            }
            wallet = updated
            updated.save()
        } catch {
            lastScanError = error.localizedDescription
        }
    }

    // MARK: - Refresh from Earth Network LCD + EarthView FVK Indexer

    func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        // Fire live FVK balance scan concurrently (zero app switching to Earth Wallet).
        let fvkTask = Task { await self.syncViewingKeyBalances() }
        defer { Task { await fvkTask.value } }

        let client = EarthLCDClient(baseURLString: config.lcdBaseURL)

        // Always read the live 1-ANML spot rate from Earth DEX Pool 1.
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

            var mergedByIndex: [UInt32: TicketRecord] = [:]
            for local in loadPrivateTickets(roundID: round.round_id) {
                mergedByIndex[local.ticket_index] = local
            }
            if let handle = wallet?.handle, !handle.isEmpty {
                let mine = try await client.smartQuery(
                    contract: contract,
                    queryObject: ["human_tickets": ["handle": handle]],
                    as: HumanTicketsPayload.self
                )
                for ticket in mine.tickets {
                    mergedByIndex[ticket.ticket_index] = ticket
                }
            }
            // Trustless FVK trial-decryption scan of all encrypted tickets in this round:
            // recovers anonymous tickets even across app kills, reinstalls, or multi-device use.
            if let rawFvk = EarthViewKeychain.load(),
               let fvk = try? EarthFullViewingKey.decode(rawFvk),
               let ekPriv = try? Curve25519.KeyAgreement.PrivateKey(rawRepresentation: fvk.ek),
               round.total_tickets > 0 {
                let discovered = await scanOwnedRoundTickets(
                    client: client,
                    contract: contract,
                    roundID: round.round_id,
                    ek: ekPriv,
                    ownerPK: fvk.ownerPK
                )
                if !discovered.isEmpty {
                    for ticket in discovered {
                        mergedByIndex[ticket.ticket_index] = ticket
                    }
                    appendPrivateTickets(roundID: round.round_id, tickets: discovered)
                }
            }
            myTickets = mergedByIndex.values.sorted { $0.ticket_index < $1.ticket_index }
            if let maxIdx = myTickets.map({ Int($0.ticket_index) }).max() {
                recordHighestBadgeTier(maxIdx)
            }
            previewTierIndex = nextTicketIndex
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
            shieldedErthUerth: 1_850_000_000,
            shieldedAnmlUanml: 24_000_000,
            hasViewingKey: false,
            lastScannedHeight: nil,
            lastScannedAt: nil,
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
        EarthViewKeychain.delete()
        clearPrivateTickets()
        clearPendingEntry()
        Task { await fvkScanner.clearCache() }
        myTickets = []
        lastScanError = nil
        previewTierIndex = 1
    }

    private func setPendingEntry(_ entry: PendingLotteryEntry?) {
        pendingLotteryEntry = entry
        if let entry, let data = try? JSONEncoder().encode(entry) {
            UserDefaults.standard.set(data, forKey: Self.pendingEntryStorageKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.pendingEntryStorageKey)
        }
    }

    private func clearPendingEntry() {
        setPendingEntry(nil)
    }

    private static func loadPendingEntry() -> PendingLotteryEntry? {
        guard let data = UserDefaults.standard.data(forKey: pendingEntryStorageKey) else { return nil }
        return try? JSONDecoder().decode(PendingLotteryEntry.self, from: data)
    }

    /// Paginates `round_tickets` on-chain and trial-decrypts each ticket's blind v2
    /// `payout_ciphertext` locally with the user's FVK (`ek`, `ownerPK`).
    private func scanOwnedRoundTickets(
        client: EarthLCDClient,
        contract: String,
        roundID: UInt64,
        ek: Curve25519.KeyAgreement.PrivateKey,
        ownerPK: EarthFr
    ) async -> [TicketRecord] {
        var found: [TicketRecord] = []
        var startAfter: UInt64? = nil
        let pageLimit: UInt32 = 200
        for _ in 0 ..< 50 {
            var q: [String: Any] = ["round_id": roundID, "limit": pageLimit]
            if let startAfter { q["start_after"] = startAfter }
            guard let page = try? await client.smartQuery(
                contract: contract,
                queryObject: ["round_tickets": q],
                as: RoundTicketsPayload.self
            ) else {
                break
            }
            for t in page.tickets {
                guard let pc = Data(base64Encoded: t.payout_pc),
                      let ct = Data(base64Encoded: t.payout_ciphertext) else {
                    continue
                }
                if EarthNoteCipher.matchesPayoutNote(
                    payoutPC: pc,
                    payoutCiphertext: ct,
                    ek: ek,
                    ownerPK: ownerPK
                ) {
                    found.append(t.asTicketRecord)
                }
            }
            if page.tickets.count < Int(pageLimit) {
                break
            }
            startAfter = page.tickets.last?.ticket_id
        }
        return found
    }

    private func loadPrivateTickets(roundID: UInt64) -> [TicketRecord] {
        guard let data = UserDefaults.standard.data(forKey: Self.privateTicketsStorageKey),
              let map = try? JSONDecoder().decode([String: [TicketRecord]].self, from: data) else {
            return []
        }
        return map[String(roundID)] ?? []
    }

    private func appendPrivateTickets(roundID: UInt64, tickets: [TicketRecord]) {
        var map: [String: [TicketRecord]] = [:]
        if let data = UserDefaults.standard.data(forKey: Self.privateTicketsStorageKey),
           let existing = try? JSONDecoder().decode([String: [TicketRecord]].self, from: data) {
            map = existing
        }
        var byIdx: [UInt32: TicketRecord] = [:]
        for t in map[String(roundID)] ?? [] { byIdx[t.ticket_index] = t }
        for t in tickets { byIdx[t.ticket_index] = t }
        map[String(roundID)] = byIdx.values.sorted { $0.ticket_index < $1.ticket_index }
        if let encoded = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(encoded, forKey: Self.privateTicketsStorageKey)
        }
    }

    private func clearPrivateTickets() {
        UserDefaults.standard.removeObject(forKey: Self.privateTicketsStorageKey)
    }

    private func applyWalletUpdate(shieldedErth: UInt64?, shieldedAnml: UInt64?, fvk: String?) {
        if let fvk, !fvk.isEmpty {
            EarthViewKeychain.save(fvk: fvk)
        }
        guard var session = wallet else { return }
        if let erth = shieldedErth { session.shieldedErthUerth = erth }
        if let anml = shieldedAnml { session.shieldedAnmlUanml = anml }
        if let fvk, !fvk.isEmpty {
            session.hasViewingKey = true
            if session.shieldedAddress.isEmpty, let decoded = try? EarthFullViewingKey.decode(fvk) {
                session.shieldedAddress = decoded.shieldedAddress
            }
        }
        wallet = session
        session.save()
    }

    private func resolveRecipientKeys(for wallet: WalletSession) -> (ownerPK: EarthFr, ekPub: Data)? {
        if let rawFvk = EarthViewKeychain.load(),
           let fvk = try? EarthFullViewingKey.decode(rawFvk) {
            return (fvk.ownerPK, fvk.ekPub)
        }
        if !wallet.shieldedAddress.isEmpty,
           let addr = try? EarthShieldedAddress.decode(wallet.shieldedAddress) {
            return (addr.ownerPK, addr.ekPub)
        }
        return nil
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
            guard wallet.registered else {
                bannerMessage = "Register your passport in Earth Wallet first."
                return
            }
            guard let recipient = resolveRecipientKeys(for: wallet) else {
                bannerMessage = "Reconnect Earth Wallet to refresh your shielded address."
                showConnectSheet = true
                return
            }
            do {
                let url = try connector.makeEnterLotteryURL(
                    contract: config.contractAddress,
                    roundID: currentRound.round_id,
                    roundStartedAt: currentRound.started_at,
                    tiers: tiers,
                    totalAmountUanml: totalPaidUanml,
                    recipientOwnerPK: recipient.ownerPK,
                    recipientEkPub: recipient.ekPub
                )
                setPendingEntry(PendingLotteryEntry(
                    roundID: currentRound.round_id,
                    tiers: tiers.map {
                        PendingTierRecord(
                            ticketIndex: $0.ticketIndex,
                            anmlMultipleBps: $0.anmlMultipleBps,
                            priceUanml: $0.priceUanml,
                            burnUanml: $0.burnUanml
                        )
                    },
                    firstTicketIndex: firstTier.ticketIndex,
                    firstAnmlMultipleBps: firstTier.anmlMultipleBps,
                    quantity: qty,
                    totalPaidUanml: totalPaidUanml,
                    totalBurnUanml: totalBurnUanml,
                    baseTicketID: currentRound.total_tickets
                ))
                if !connector.open(url) {
                    clearPendingEntry()
                    bannerMessage = "Install Earth Wallet to enter the round."
                }
            } catch {
                bannerMessage = "Could not build encrypted payout note."
            }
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
            clearPendingEntry()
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

    // MARK: - Settle Lottery Round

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
                clearPendingEntry()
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

    // MARK: - WalletLink Callback Handling

    func handleIncomingURL(_ url: URL) {
        guard let result = connector.handleCallback(url) else { return }
        switch result {
        case let .connected(session, fvk):
            if let fvk, !fvk.isEmpty {
                EarthViewKeychain.save(fvk: fvk)
            }
            wallet = session
            session.save()
            showConnectSheet = false
            bannerMessage = nil
            Task { await refresh() }

        case .revoked:
            disconnectWallet()
            bannerMessage = "Disconnected in Earth Wallet."

        case let .privateContractExecuted(txHash, erth, anml, fvk):
            applyWalletUpdate(shieldedErth: erth, shieldedAnml: anml, fvk: fvk)
            if let pending = pendingLotteryEntry ?? Self.loadPendingEntry() {
                clearPendingEntry()
                let now = UInt64(Date().timeIntervalSince1970)
                let newRecords = pending.tiers.enumerated().map { offset, tier in
                    TicketRecord(
                        ticket_id: pending.baseTicketID + UInt64(offset),
                        ticket_index: UInt32(tier.ticketIndex),
                        anml_multiple_bps: tier.anmlMultipleBps,
                        paid_uanml: String(tier.priceUanml),
                        burned_anml_uanml: String(tier.burnUanml),
                        entered_at: now
                    )
                }
                appendPrivateTickets(roundID: pending.roundID, tickets: newRecords)
                var byIdx: [UInt32: TicketRecord] = [:]
                for t in myTickets { byIdx[t.ticket_index] = t }
                for t in newRecords { byIdx[t.ticket_index] = t }
                myTickets = byIdx.values.sorted { $0.ticket_index < $1.ticket_index }

                recordHighestBadgeTier(pending.firstTicketIndex + max(0, pending.quantity - 1))
                previewTierIndex = nextTicketIndex
                acquiredReveal = AcquiredTicketEvent(
                    roundID: pending.roundID,
                    ticketIndex: pending.firstTicketIndex,
                    ticketCount: pending.quantity,
                    anmlMultipleBps: pending.firstAnmlMultipleBps,
                    paidUanml: pending.totalPaidUanml,
                    burnedUanml: pending.totalBurnUanml,
                    txHash: txHash,
                    isSimulated: false
                )
                ticketQuantity = 1
            } else {
                bannerMessage = "Private call confirmed (\(txHash.prefix(10))…)."
            }
            Task { await refresh() }

        case let .contractExecuted(action, txHash, erth, anml, fvk):
            applyWalletUpdate(shieldedErth: erth, shieldedAnml: anml, fvk: fvk)
            bannerMessage = "\(action.replacingOccurrences(of: "_", with: " ").capitalized) sent (\(txHash.prefix(10))…)."
            Task { await refresh() }

        case .cancelled:
            clearPendingEntry()
            bannerMessage = "Cancelled in Earth Wallet."

        case let .error(message):
            clearPendingEntry()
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
