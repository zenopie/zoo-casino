import Foundation

/// Configuration persisted in UserDefaults for Earth Network LCD & contract endpoints.
struct ZooConfig: Codable, Equatable {
    var lcdBaseURL: String = "https://lcd.erth.network"
    var contractAddress: String = "earth14hj2tavq8fpesdwxxcu44rty3hh90vhujrvcmstl4zr3txmfvw9sc2aa9c"
    var caretakerOptionID: UInt64? = 2
    var usePreviewFallback: Bool = false

    var isLiveContractConfigured: Bool {
        !contractAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static let storageKey = "zoo.casino.config.v2"

    static func load() -> ZooConfig {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let cfg = try? JSONDecoder().decode(ZooConfig.self, from: data) else {
            return ZooConfig()
        }
        return cfg
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}

/// Connected Earth Wallet read-only session (no private keys ever touch Zoo Casino).
struct WalletSession: Codable, Equatable {
    var handle: String
    var registered: Bool
    var address: String
    var shieldedAddress: String
    var publicErthUerth: UInt64
    var shieldedErthUerth: UInt64
    var shieldedAnmlUanml: UInt64
    var isSandboxDemo: Bool

    var displayHandle: String {
        handle.isEmpty ? "Unclaimed" : "@\(handle)"
    }

    var totalErthUerth: UInt64 {
        publicErthUerth &+ shieldedErthUerth
    }

    static let storageKey = "zoo.casino.wallet.session.v1"

    static func load() -> WalletSession? {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let s = try? JSONDecoder().decode(WalletSession.self, from: data) else {
            return nil
        }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}

// MARK: - Contract Query Models (mirror zoo-casino/contract/src/msg.rs)

struct WinnerRecord: Codable, Identifiable, Equatable {
    var id: String { "\(ticket_id)-\(prize_tier)" }
    let ticket_id: UInt64
    let handle: String
    let prize_tier: String
    let amount_uanml: String

    var amountValue: UInt64 { UInt64(amount_uanml) ?? 0 }

    enum CodingKeys: String, CodingKey {
        case ticket_id, handle, prize_tier, amount_uanml, amount_uerth
    }

    init(ticket_id: UInt64, handle: String, prize_tier: String, amount_uanml: String) {
        self.ticket_id = ticket_id
        self.handle = handle
        self.prize_tier = prize_tier
        self.amount_uanml = amount_uanml
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ticket_id = try c.decode(UInt64.self, forKey: .ticket_id)
        handle = try c.decode(String.self, forKey: .handle)
        prize_tier = try c.decode(String.self, forKey: .prize_tier)
        amount_uanml = (try? c.decode(String.self, forKey: .amount_uanml))
            ?? (try? c.decode(String.self, forKey: .amount_uerth))
            ?? "0"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ticket_id, forKey: .ticket_id)
        try c.encode(handle, forKey: .handle)
        try c.encode(prize_tier, forKey: .prize_tier)
        try c.encode(amount_uanml, forKey: .amount_uanml)
    }
}

struct RoundSnapshot: Codable, Identifiable, Equatable {
    var id: UInt64 { round_id }
    let round_id: UInt64
    let started_at: UInt64
    let ends_at: UInt64
    let target_drand_round: UInt64
    /// Base price of Ticket #1 in uanml (1_000_000 = 1 ANML).
    let base_price_uanml: String
    let grand_jackpot_uanml: String
    let guaranteed_pool_uanml: String
    let round_burned_uerth: String
    let caretaker_inflow_uanml: String
    let total_tickets: UInt64
    let unique_humans: UInt64
    let settled: Bool
    let jackpot_won: Bool
    let randomness_hex: String?
    let winners: [WinnerRecord]
    /// True if decoded from legacy v1 uerth contract fields prior to v1.8.0 migration.
    let isLegacyUerth: Bool

    var basePriceValue: UInt64 { UInt64(base_price_uanml) ?? 1_000_000 }
    var grandJackpotValue: UInt64 { UInt64(grand_jackpot_uanml) ?? 0 }
    var guaranteedPoolValue: UInt64 { UInt64(guaranteed_pool_uanml) ?? 0 }
    var roundBurnedValue: UInt64 { UInt64(round_burned_uerth) ?? 0 }
    var caretakerInflowValue: UInt64 { UInt64(caretaker_inflow_uanml) ?? 0 }
    var totalPotValue: UInt64 { grandJackpotValue &+ guaranteedPoolValue }

    enum CodingKeys: String, CodingKey {
        case round_id, started_at, ends_at, target_drand_round
        case base_price_uanml, base_price_uerth
        case grand_jackpot_uanml, grand_jackpot_uerth
        case guaranteed_pool_uanml, guaranteed_pool_uerth
        case round_burned_uerth
        case caretaker_inflow_uanml, caretaker_inflow_uerth
        case total_tickets, unique_humans, settled, jackpot_won, randomness_hex, winners
    }

    init(
        round_id: UInt64,
        started_at: UInt64,
        ends_at: UInt64,
        target_drand_round: UInt64,
        base_price_uanml: String = "1000000",
        grand_jackpot_uanml: String,
        guaranteed_pool_uanml: String,
        round_burned_uerth: String,
        caretaker_inflow_uanml: String,
        total_tickets: UInt64,
        unique_humans: UInt64,
        settled: Bool,
        jackpot_won: Bool,
        randomness_hex: String?,
        winners: [WinnerRecord],
        isLegacyUerth: Bool = false
    ) {
        self.round_id = round_id
        self.started_at = started_at
        self.ends_at = ends_at
        self.target_drand_round = target_drand_round
        self.base_price_uanml = base_price_uanml
        self.grand_jackpot_uanml = grand_jackpot_uanml
        self.guaranteed_pool_uanml = guaranteed_pool_uanml
        self.round_burned_uerth = round_burned_uerth
        self.caretaker_inflow_uanml = caretaker_inflow_uanml
        self.total_tickets = total_tickets
        self.unique_humans = unique_humans
        self.settled = settled
        self.jackpot_won = jackpot_won
        self.randomness_hex = randomness_hex
        self.winners = winners
        self.isLegacyUerth = isLegacyUerth
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        round_id = try c.decode(UInt64.self, forKey: .round_id)
        started_at = try c.decode(UInt64.self, forKey: .started_at)
        ends_at = try c.decode(UInt64.self, forKey: .ends_at)
        target_drand_round = try c.decode(UInt64.self, forKey: .target_drand_round)
        if let baseAnml = try? c.decode(String.self, forKey: .base_price_uanml) {
            base_price_uanml = baseAnml
            grand_jackpot_uanml = (try? c.decode(String.self, forKey: .grand_jackpot_uanml)) ?? "0"
            guaranteed_pool_uanml = (try? c.decode(String.self, forKey: .guaranteed_pool_uanml)) ?? "0"
            caretaker_inflow_uanml = (try? c.decode(String.self, forKey: .caretaker_inflow_uanml)) ?? "0"
            isLegacyUerth = false
        } else {
            // Legacy v1 contract before v1.8.0 migration: convert uerth pools to uanml via base_price_uerth.
            let spotUerth = Double((try? c.decode(String.self, forKey: .base_price_uerth)) ?? "1000000") ?? 1_000_000
            func toUanml(_ uerthStr: String?) -> String {
                guard let raw = uerthStr, let v = Double(raw), spotUerth > 0 else { return "0" }
                return String(UInt64((v / spotUerth) * 1_000_000.0))
            }
            base_price_uanml = "1000000"
            grand_jackpot_uanml = toUanml(try? c.decode(String.self, forKey: .grand_jackpot_uerth))
            guaranteed_pool_uanml = toUanml(try? c.decode(String.self, forKey: .guaranteed_pool_uerth))
            caretaker_inflow_uanml = toUanml(try? c.decode(String.self, forKey: .caretaker_inflow_uerth))
            isLegacyUerth = true
        }
        round_burned_uerth = (try? c.decode(String.self, forKey: .round_burned_uerth)) ?? "0"
        total_tickets = try c.decode(UInt64.self, forKey: .total_tickets)
        unique_humans = try c.decode(UInt64.self, forKey: .unique_humans)
        settled = try c.decode(Bool.self, forKey: .settled)
        jackpot_won = try c.decode(Bool.self, forKey: .jackpot_won)
        randomness_hex = try? c.decode(String.self, forKey: .randomness_hex)
        winners = (try? c.decode([WinnerRecord].self, forKey: .winners)) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(round_id, forKey: .round_id)
        try c.encode(started_at, forKey: .started_at)
        try c.encode(ends_at, forKey: .ends_at)
        try c.encode(target_drand_round, forKey: .target_drand_round)
        try c.encode(base_price_uanml, forKey: .base_price_uanml)
        try c.encode(grand_jackpot_uanml, forKey: .grand_jackpot_uanml)
        try c.encode(guaranteed_pool_uanml, forKey: .guaranteed_pool_uanml)
        try c.encode(round_burned_uerth, forKey: .round_burned_uerth)
        try c.encode(caretaker_inflow_uanml, forKey: .caretaker_inflow_uanml)
        try c.encode(total_tickets, forKey: .total_tickets)
        try c.encode(unique_humans, forKey: .unique_humans)
        try c.encode(settled, forKey: .settled)
        try c.encode(jackpot_won, forKey: .jackpot_won)
        try c.encodeIfPresent(randomness_hex, forKey: .randomness_hex)
        try c.encode(winners, forKey: .winners)
    }
}

struct TicketRecord: Codable, Identifiable, Equatable {
    var id: UInt64 { ticket_id }
    let ticket_id: UInt64
    let ticket_index: UInt32
    /// ANML multiple in basis points (10_000 = 1 ANML, 20_000 = 2 ANML, 40_000 = 4 ANML).
    let anml_multiple_bps: UInt64
    let paid_uanml: String
    let burned_anml_uanml: String
    let entered_at: UInt64

    var paidValue: UInt64 { UInt64(paid_uanml) ?? 0 }
    var burnedValue: UInt64 { UInt64(burned_anml_uanml) ?? 0 }
    var anmlLabel: String { ZooFormat.anmlMultiple(bps: anml_multiple_bps) }

    enum CodingKeys: String, CodingKey {
        case ticket_id, ticket_index, anml_multiple_bps, paid_uanml, paid_uerth, burned_anml_uanml, burned_uerth, entered_at
    }

    init(
        ticket_id: UInt64,
        ticket_index: UInt32,
        anml_multiple_bps: UInt64,
        paid_uanml: String,
        burned_anml_uanml: String,
        entered_at: UInt64
    ) {
        self.ticket_id = ticket_id
        self.ticket_index = ticket_index
        self.anml_multiple_bps = anml_multiple_bps
        self.paid_uanml = paid_uanml
        self.burned_anml_uanml = burned_anml_uanml
        self.entered_at = entered_at
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ticket_id = try c.decode(UInt64.self, forKey: .ticket_id)
        ticket_index = try c.decode(UInt32.self, forKey: .ticket_index)
        anml_multiple_bps = try c.decode(UInt64.self, forKey: .anml_multiple_bps)
        if let p = try? c.decode(String.self, forKey: .paid_uanml) {
            paid_uanml = p
            burned_anml_uanml = (try? c.decode(String.self, forKey: .burned_anml_uanml)) ?? "0"
        } else {
            let uanml = (anml_multiple_bps * 1_000_000) / 10_000
            paid_uanml = String(uanml)
            let bps: UInt64 = ticket_index == 1 ? 1_000 : 1_500
            burned_anml_uanml = String((uanml * bps) / 10_000)
        }
        entered_at = try c.decode(UInt64.self, forKey: .entered_at)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ticket_id, forKey: .ticket_id)
        try c.encode(ticket_index, forKey: .ticket_index)
        try c.encode(anml_multiple_bps, forKey: .anml_multiple_bps)
        try c.encode(paid_uanml, forKey: .paid_uanml)
        try c.encode(burned_anml_uanml, forKey: .burned_anml_uanml)
        try c.encode(entered_at, forKey: .entered_at)
    }
}

struct HumanTicketsPayload: Codable, Equatable {
    let round_id: UInt64
    let handle: String
    let tickets: [TicketRecord]
}

struct LedgerStatsPayload: Codable, Equatable {
    let current_round_id: UInt64
    let total_erth_burned_uerth: String
    let total_prizes_paid_uanml: String
    let total_caretaker_received_uanml: String
    let total_tickets_sold: UInt64
    let current_grand_jackpot_uanml: String
    let caretaker_option_id: UInt64?
    let caretaker_pending_uerth: String

    var totalBurnedValue: UInt64 { UInt64(total_erth_burned_uerth) ?? 0 }
    var totalPrizesValue: UInt64 { UInt64(total_prizes_paid_uanml) ?? 0 }
    var totalCaretakerValue: UInt64 { UInt64(total_caretaker_received_uanml) ?? 0 }
    var caretakerPendingValue: UInt64 { UInt64(caretaker_pending_uerth) ?? 0 }

    enum CodingKeys: String, CodingKey {
        case current_round_id, total_erth_burned_uerth
        case total_prizes_paid_uanml, total_prizes_paid_uerth
        case total_caretaker_received_uanml, total_caretaker_received_uerth
        case total_tickets_sold
        case current_grand_jackpot_uanml, current_grand_jackpot_uerth
        case caretaker_option_id, caretaker_pending_uerth
    }

    init(
        current_round_id: UInt64,
        total_erth_burned_uerth: String,
        total_prizes_paid_uanml: String,
        total_caretaker_received_uanml: String,
        total_tickets_sold: UInt64,
        current_grand_jackpot_uanml: String,
        caretaker_option_id: UInt64?,
        caretaker_pending_uerth: String
    ) {
        self.current_round_id = current_round_id
        self.total_erth_burned_uerth = total_erth_burned_uerth
        self.total_prizes_paid_uanml = total_prizes_paid_uanml
        self.total_caretaker_received_uanml = total_caretaker_received_uanml
        self.total_tickets_sold = total_tickets_sold
        self.current_grand_jackpot_uanml = current_grand_jackpot_uanml
        self.caretaker_option_id = caretaker_option_id
        self.caretaker_pending_uerth = caretaker_pending_uerth
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        current_round_id = try c.decode(UInt64.self, forKey: .current_round_id)
        total_erth_burned_uerth = (try? c.decode(String.self, forKey: .total_erth_burned_uerth)) ?? "0"
        total_prizes_paid_uanml = (try? c.decode(String.self, forKey: .total_prizes_paid_uanml)) ?? "0"
        total_caretaker_received_uanml = (try? c.decode(String.self, forKey: .total_caretaker_received_uanml)) ?? "0"
        total_tickets_sold = try c.decode(UInt64.self, forKey: .total_tickets_sold)
        current_grand_jackpot_uanml = (try? c.decode(String.self, forKey: .current_grand_jackpot_uanml)) ?? "0"
        caretaker_option_id = try? c.decode(UInt64.self, forKey: .caretaker_option_id)
        caretaker_pending_uerth = (try? c.decode(String.self, forKey: .caretaker_pending_uerth)) ?? "0"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(current_round_id, forKey: .current_round_id)
        try c.encode(total_erth_burned_uerth, forKey: .total_erth_burned_uerth)
        try c.encode(total_prizes_paid_uanml, forKey: .total_prizes_paid_uanml)
        try c.encode(total_caretaker_received_uanml, forKey: .total_caretaker_received_uanml)
        try c.encode(total_tickets_sold, forKey: .total_tickets_sold)
        try c.encode(current_grand_jackpot_uanml, forKey: .current_grand_jackpot_uanml)
        try c.encodeIfPresent(caretaker_option_id, forKey: .caretaker_option_id)
        try c.encode(caretaker_pending_uerth, forKey: .caretaker_pending_uerth)
    }
}

struct RecentDrawsPayload: Codable, Equatable {
    let draws: [RoundSnapshot]
}

// MARK: - Zoo Derby Models (mirror contract/src/msg.rs)

struct DerbyLaneView: Codable, Identifiable, Equatable {
    var id: UInt8 { lane }
    let lane: UInt8
    let name: String
    let pool_uanml: String
    let bet_count: UInt64

    var poolValue: UInt64 { UInt64(pool_uanml) ?? 0 }

    var symbol: String {
        switch lane {
        case 0: "crown.fill"
        case 1: "bolt.fill"
        case 2: "eye.fill"
        case 3: "leaf.fill"
        case 4: "water.waves"
        default: "wind"
        }
    }
}

struct DerbyRaceSnapshot: Codable, Identifiable, Equatable {
    var id: UInt64 { race_id }
    let race_id: UInt64
    let started_at: UInt64
    let ends_at: UInt64
    let target_drand_round: UInt64
    let base_price_uanml: String
    let total_pool_uanml: String
    let rollover_in_uanml: String
    let total_bets: UInt64
    let unique_humans: UInt64
    let lanes: [DerbyLaneView]
    let settled: Bool
    let winning_lane: UInt8?
    let rolled_over: Bool
    let randomness_hex: String?

    var basePriceValue: UInt64 { UInt64(base_price_uanml) ?? 250_000 }
    var totalPoolValue: UInt64 { UInt64(total_pool_uanml) ?? 0 }
    var rolloverValue: UInt64 { UInt64(rollover_in_uanml) ?? 0 }

    func multiplierText(for lane: DerbyLaneView) -> String {
        guard totalPoolValue > 0 else { return "—" }
        let laneStake = lane.poolValue
        guard laneStake > 0 else { return "OPEN" }
        let mult = Double(totalPoolValue) / Double(laneStake)
        if mult >= 10 { return String(format: "%.1f×", mult) }
        return String(format: "%.2f×", mult)
    }
}

struct RecentDerbyPayload: Codable, Equatable {
    let races: [DerbyRaceSnapshot]
}

struct DerbyBetRecord: Codable, Identifiable, Equatable {
    var id: UInt64 { bet_id }
    let bet_id: UInt64
    let bet_index: UInt32
    let lane: UInt8
    let paid_uanml: String
    let net_stake_uanml: String
    let entered_at: UInt64

    var paidValue: UInt64 { UInt64(paid_uanml) ?? 0 }
}

struct HumanDerbyBetsPayload: Codable, Equatable {
    let race_id: UInt64
    let handle: String
    let bets: [DerbyBetRecord]
}

/// Menagerie naming for each doubling ticket tier (1, 2, 4, 8, ... ANML).
struct EscalatorTier: Identifiable, Equatable {
    var id: Int { ticketIndex }
    let ticketIndex: Int
    /// ANML multiple in basis points (10_000 = 1 ANML, 20_000 = 2 ANML, 40_000 = 4 ANML).
    let anmlMultipleBps: UInt64
    let priceUanml: UInt64
    let burnBps: Int
    let burnUanml: UInt64
    let owned: Bool
    let isNextToBuy: Bool

    var isFree: Bool {
        priceUanml == 0
    }

    var priceDisplay: String {
        isFree ? "FREE" : "\(ZooFormat.anml(priceUanml)) ANML"
    }

    var anmlLabel: String {
        isFree ? "FREE" : ZooFormat.anmlMultiple(bps: anmlMultipleBps)
    }

    var title: String {
        switch ticketIndex {
        case 1: "Panthère"
        case 2: "Cerf"
        case 3: "Faucon"
        case 4: "Lion"
        case 5: "Griffon"
        case 6: "Souverain"
        default: "Impérial \(ticketIndex)"
        }
    }

    var burnPercentText: String {
        "\(burnBps / 100)%"
    }
}

// MARK: - Formatting Utilities (6 decimal places for both ERTH and ANML)

enum ZooFormat {
    static let micro: Double = 1_000_000.0

    static func anml(_ uanml: UInt64, maxDecimals: Int = 2) -> String {
        let value = Double(uanml) / micro
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.minimumFractionDigits = 0
        fmt.maximumFractionDigits = value >= 100 ? 0 : maxDecimals
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: value)) ?? "0"
    }

    static func erthEquivalent(uanml: UInt64, oneAnmlUerth: UInt64) -> String {
        let anml = Double(uanml) / micro
        let erth = anml * (Double(oneAnmlUerth) / micro)
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.maximumFractionDigits = 0
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: erth)) ?? "0"
    }

    static func erth(_ uerth: UInt64, maxDecimals: Int = 2) -> String {
        let value = Double(uerth) / micro
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.minimumFractionDigits = value < 100 && maxDecimals >= 2 ? 2 : 0
        fmt.maximumFractionDigits = maxDecimals
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: value)) ?? "0"
    }

    static func erthWhole(_ uerth: UInt64) -> String {
        let value = Double(uerth) / micro
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.maximumFractionDigits = 0
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: value)) ?? "0"
    }

    static func anmlMultiple(bps: UInt64) -> String {
        let value = Double(bps) / 10_000.0
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.minimumFractionDigits = 0
        fmt.maximumFractionDigits = value < 10 ? 2 : (value < 100 ? 1 : 0)
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: value)) ?? "1"
    }

    /// Weekly Lottery pricing: Ticket #1 is FREE (0 ANML), then doubles from Ticket #2 (`base * 2^(k-2)`).
    static func steppedTier(basePriceUanml: UInt64, ticketIndex: Int) -> (anmlMultipleBps: UInt64, priceUanml: UInt64) {
        if ticketIndex <= 1 {
            return (0, 0)
        }
        let shift = UInt64(max(0, min(20, ticketIndex - 2)))
        let mult = UInt64(1) << shift
        let multBps = mult.multipliedReportingOverflow(by: 10_000).partialValue
        let price = basePriceUanml.multipliedReportingOverflow(by: mult).partialValue
        return (multBps, price)
    }

    static func anmlEquivalent(uerth: UInt64, basePriceUerth: UInt64) -> String {
        guard basePriceUerth > 0 else { return "0" }
        let anml = Double(uerth) / Double(basePriceUerth)
        let fmt = NumberFormatter()
        fmt.numberStyle = .decimal
        fmt.maximumFractionDigits = anml >= 100 ? 0 : 1
        fmt.groupingSeparator = ","
        return fmt.string(from: NSNumber(value: anml)) ?? "0"
    }

    static func countdown(until endsAt: UInt64, now: UInt64) -> (days: Int, hours: Int, minutes: Int, seconds: Int) {
        let rem = endsAt > now ? Int(endsAt - now) : 0
        let d = rem / 86_400
        let h = (rem % 86_400) / 3_600
        let m = (rem % 3_600) / 60
        let s = rem % 60
        return (d, h, m, s)
    }

    static func oddsPercent(ticketsOwned: Int, totalTickets: UInt64, adding: Int = 0) -> String {
        let num = Double(ticketsOwned + adding)
        let den = Double(max(1, Int(totalTickets) + adding))
        let pct = (num / den) * 100.0
        if pct >= 10 { return String(format: "%.1f%%", pct) }
        if pct >= 0.1 { return String(format: "%.2f%%", pct) }
        return "<0.1%"
    }
}
