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

    /// Selected ticket tier being previewed on The Escalator (1-indexed).
    var previewTierIndex: Int = 1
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
        let anmlMultipleBps: UInt64
        let paidUerth: UInt64
        let burnedUerth: UInt64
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
    var nextTicketIndex: Int { min(12, ownedCount + 1) }

    var basePriceUerth: UInt64 {
        currentRound.basePriceValue
    }

    var escalatorTiers: [EscalatorTier] {
        let count = max(6, min(12, nextTicketIndex + 4))
        return (1 ... count).map { idx in
            let (multBps, price) = ZooFormat.steppedTier(basePriceUerth: basePriceUerth, ticketIndex: idx)
            let burnBps = idx == 1 ? 1_000 : 1_500
            let burn = (price * UInt64(burnBps)) / 10_000
            return EscalatorTier(
                ticketIndex: idx,
                anmlMultipleBps: multBps,
                priceUerth: price,
                burnBps: burnBps,
                burnUerth: burn,
                owned: idx <= ownedCount,
                isNextToBuy: idx == nextTicketIndex
            )
        }
    }

    var nextTierToBuy: EscalatorTier {
        escalatorTiers.first(where: { $0.isNextToBuy }) ?? escalatorTiers[0]
    }

    var previewedTier: EscalatorTier {
        escalatorTiers.first(where: { $0.ticketIndex == previewTierIndex }) ?? nextTierToBuy
    }

    // MARK: - Refresh from Earth Network LCD

    func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        let client = EarthLCDClient(baseURLString: config.lcdBaseURL)

        // Always try reading the real live 1-ANML spot rate from Earth DEX Pool 1!
        if let spot = await client.fetchOneAnmlInUerth() {
            liveOneAnmlUerth = spot
            if isPreviewMode {
                currentRound = Self.makePreviewRound(
                    basePriceUerth: spot,
                    existingTickets: myTickets,
                    extraBurn: myTickets.reduce(0) { $0 + $1.burnedValue },
                    extraTickets: UInt64(myTickets.count)
                )
            }
        }

        if let optID = config.caretakerOptionID,
           let ct = await client.fetchCaretakerOptionShare(optionID: optID) {
            caretakerSharePercent = ct.voteSharePercent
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
                currentRound = Self.makePreviewRound(basePriceUerth: liveOneAnmlUerth ?? 86_651_354_645)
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

    func acquireNextTicket() {
        guard let wallet else {
            showConnectSheet = true
            return
        }
        let tier = nextTierToBuy

        if !isPreviewMode, config.isLiveContractConfigured, !wallet.isSandboxDemo {
            guard !wallet.handle.isEmpty else {
                bannerMessage = "Claim a @handle in Earth Wallet first."
                return
            }
            let url = connector.makeEnterLotteryURL(
                contract: config.contractAddress,
                roundID: currentRound.round_id,
                handle: wallet.handle,
                tier: tier
            )
            connector.open(url)
            return
        }

        // Sandbox Preview Mode: simulate ticket acquisition locally so every
        // doubling step, ERTH burn counter, and embossed ticket reveal works on Simulator.
        let newID = currentRound.total_tickets
        let record = TicketRecord(
            ticket_id: newID,
            ticket_index: UInt32(tier.ticketIndex),
            anml_multiple_bps: tier.anmlMultipleBps,
            paid_uerth: String(tier.priceUerth),
            burned_uerth: String(tier.burnUerth),
            entered_at: nowUnix
        )
        myTickets.append(record)

        let net = tier.priceUerth - tier.burnUerth
        let toJP = (net * 6_500) / 10_000
        let toGuar = net - toJP

        currentRound = RoundSnapshot(
            round_id: currentRound.round_id,
            started_at: currentRound.started_at,
            ends_at: currentRound.ends_at,
            target_drand_round: currentRound.target_drand_round,
            base_price_uerth: currentRound.base_price_uerth,
            grand_jackpot_uerth: String(currentRound.grandJackpotValue + toJP),
            guaranteed_pool_uerth: String(currentRound.guaranteedPoolValue + toGuar),
            round_burned_uerth: String(currentRound.roundBurnedValue + tier.burnUerth),
            caretaker_inflow_uerth: currentRound.caretaker_inflow_uerth,
            total_tickets: currentRound.total_tickets + 1,
            unique_humans: currentRound.unique_humans + (myTickets.count == 1 ? 1 : 0),
            settled: false,
            jackpot_won: false,
            randomness_hex: nil,
            winners: []
        )
        ledgerStats = LedgerStatsPayload(
            current_round_id: ledgerStats.current_round_id,
            total_erth_burned_uerth: String(ledgerStats.totalBurnedValue + tier.burnUerth),
            total_prizes_paid_uerth: ledgerStats.total_prizes_paid_uerth,
            total_caretaker_received_uerth: ledgerStats.total_caretaker_received_uerth,
            total_tickets_sold: ledgerStats.total_tickets_sold + 1,
            current_grand_jackpot_uerth: currentRound.grand_jackpot_uerth,
            caretaker_option_id: ledgerStats.caretaker_option_id,
            caretaker_pending_uerth: ledgerStats.caretaker_pending_uerth
        )

        var updatedWallet = wallet
        if updatedWallet.publicErthUerth >= tier.priceUerth {
            updatedWallet.publicErthUerth -= tier.priceUerth
        }
        self.wallet = updatedWallet
        updatedWallet.save()

        previewTierIndex = nextTicketIndex
        acquiredReveal = AcquiredTicketEvent(
            roundID: currentRound.round_id,
            ticketIndex: tier.ticketIndex,
            anmlMultipleBps: tier.anmlMultipleBps,
            paidUerth: tier.priceUerth,
            burnedUerth: tier.burnUerth,
            txHash: "PREVIEW-\(UUID().uuidString.prefix(8).uppercased())",
            isSimulated: true
        )
    }

    func openCaretakerVoteInWallet() {
        let url = connector.makeVoteCaretakerURL(optionID: config.caretakerOptionID)
        if connector.isEarthWalletInstalled {
            connector.open(url)
        } else {
            bannerMessage = "Install Earth Wallet to vote."
        }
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
        bannerMessage = "Placed Bet #\(betIdx) (\(ZooFormat.erth(price)) ANML) on \(laneName)."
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

        case let .ticketSubmitted(txHash, roundID, ticketIndex):
            let tier = escalatorTiers.first(where: { $0.ticketIndex == ticketIndex }) ?? nextTierToBuy
            acquiredReveal = AcquiredTicketEvent(
                roundID: roundID,
                ticketIndex: ticketIndex,
                anmlMultipleBps: tier.anmlMultipleBps,
                paidUerth: tier.priceUerth,
                burnedUerth: tier.burnUerth,
                txHash: txHash,
                isSimulated: false
            )
            Task { await refresh() }

        case let .contractExecuted(action, txHash):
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
            base_price_uerth: "0",
            grand_jackpot_uerth: "0",
            guaranteed_pool_uerth: "0",
            round_burned_uerth: "0",
            caretaker_inflow_uerth: "0",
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
            total_prizes_paid_uerth: "0",
            total_caretaker_received_uerth: "0",
            total_tickets_sold: 0,
            current_grand_jackpot_uerth: "0",
            caretaker_option_id: 2,
            caretaker_pending_uerth: "0"
        )
    }

    private static func makePreviewRound(
        basePriceUerth: UInt64,
        existingTickets: [TicketRecord] = [],
        extraBurn: UInt64 = 0,
        extraTickets: UInt64 = 0
    ) -> RoundSnapshot {
        let now = UInt64(Date().timeIntervalSince1970)
        let ends = now + 4 * 86_400 + 11 * 3_600 + 32 * 60
        let extraPaid = existingTickets.reduce(UInt64(0)) { $0 + $1.paidValue }
        let extraNet = extraPaid > extraBurn ? extraPaid - extraBurn : 0
        let extraJP = (extraNet * 6_500) / 10_000
        let extraGuar = extraNet - extraJP

        return RoundSnapshot(
            round_id: 14,
            started_at: now - 2 * 86_400,
            ends_at: ends,
            target_drand_round: 21_482_900,
            base_price_uerth: String(basePriceUerth),
            grand_jackpot_uerth: String(142_850_000_000 + extraJP),
            guaranteed_pool_uerth: String(24_620_000_000 + extraGuar),
            round_burned_uerth: String(8_410_000_000 + extraBurn),
            caretaker_inflow_uerth: String(19_440_000_000),
            total_tickets: 618 + extraTickets,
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
                base_price_uerth: "24800000",
                grand_jackpot_uerth: "118400000000",
                guaranteed_pool_uerth: "21200000000",
                round_burned_uerth: "7320000000",
                caretaker_inflow_uerth: "18900000000",
                total_tickets: 544,
                unique_humans: 376,
                settled: true,
                jackpot_won: false,
                randomness_hex: "8a91c4e0f23b1098a77d4f22c1b09e8f11223344556677889900aabbccddeeff",
                winners: [
                    WinnerRecord(ticket_id: 214, handle: "solenne", prize_tier: "Salon Grand Prize", amount_uerth: "12720000000"),
                    WinnerRecord(ticket_id: 88, handle: "kieran", prize_tier: "Lucky Human", amount_uerth: "1696000000"),
                    WinnerRecord(ticket_id: 401, handle: "nadia", prize_tier: "Lucky Human", amount_uerth: "1696000000"),
                ]
            ),
            RoundSnapshot(
                round_id: 12,
                started_at: now - 16 * 86_400,
                ends_at: now - 9 * 86_400,
                target_drand_round: 21_079_700,
                base_price_uerth: "23900000",
                grand_jackpot_uerth: "96100000000",
                guaranteed_pool_uerth: "19850000000",
                round_burned_uerth: "6890000000",
                caretaker_inflow_uerth: "17600000000",
                total_tickets: 492,
                unique_humans: 341,
                settled: true,
                jackpot_won: true,
                randomness_hex: "4f72a1c90e84b312d001f8a9c4b6e2d1a0b9c8d7e6f504132231405968778695",
                winners: [
                    WinnerRecord(ticket_id: 19, handle: "matteo", prize_tier: "Grand Jackpot", amount_uerth: "96100000000"),
                    WinnerRecord(ticket_id: 311, handle: "elena", prize_tier: "Salon Grand Prize", amount_uerth: "11910000000"),
                ]
            ),
        ]
    }

    private static func makePreviewLedger() -> LedgerStatsPayload {
        LedgerStatsPayload(
            current_round_id: 14,
            total_erth_burned_uerth: "94280000000",
            total_prizes_paid_uerth: "612400000000",
            total_caretaker_received_uerth: "218500000000",
            total_tickets_sold: 6_842,
            current_grand_jackpot_uerth: "142850000000",
            caretaker_option_id: 7,
            caretaker_pending_uerth: "4120000000"
        )
    }
}
