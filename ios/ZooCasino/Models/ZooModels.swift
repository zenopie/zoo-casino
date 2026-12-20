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
    let amount_uerth: String

    var amountValue: UInt64 { UInt64(amount_uerth) ?? 0 }
}

struct RoundSnapshot: Codable, Identifiable, Equatable {
    var id: UInt64 { round_id }
    let round_id: UInt64
    let started_at: UInt64
    let ends_at: UInt64
    let target_drand_round: UInt64
    let base_price_uerth: String
    let grand_jackpot_uerth: String
    let guaranteed_pool_uerth: String
    let round_burned_uerth: String
    let caretaker_inflow_uerth: String
    let total_tickets: UInt64
    let unique_humans: UInt64
    let settled: Bool
    let jackpot_won: Bool
    let randomness_hex: String?
    let winners: [WinnerRecord]

    var basePriceValue: UInt64 { UInt64(base_price_uerth) ?? 25_000_000 }
    var grandJackpotValue: UInt64 { UInt64(grand_jackpot_uerth) ?? 0 }
    var guaranteedPoolValue: UInt64 { UInt64(guaranteed_pool_uerth) ?? 0 }
    var roundBurnedValue: UInt64 { UInt64(round_burned_uerth) ?? 0 }
    var caretakerInflowValue: UInt64 { UInt64(caretaker_inflow_uerth) ?? 0 }
    var totalPotValue: UInt64 { grandJackpotValue &+ guaranteedPoolValue }
}

struct TicketRecord: Codable, Identifiable, Equatable {
    var id: UInt64 { ticket_id }
    let ticket_id: UInt64
    let ticket_index: UInt32
    /// ANML multiple in basis points (10_000 = 1 ANML, 20_000 = 2 ANML, 40_000 = 4 ANML).
    let anml_multiple_bps: UInt64
    let paid_uerth: String
    let burned_uerth: String
    let entered_at: UInt64

    var paidValue: UInt64 { UInt64(paid_uerth) ?? 0 }
    var burnedValue: UInt64 { UInt64(burned_uerth) ?? 0 }
    var anmlLabel: String { ZooFormat.anmlMultiple(bps: anml_multiple_bps) }
}

struct HumanTicketsPayload: Codable, Equatable {
    let round_id: UInt64
    let handle: String
    let tickets: [TicketRecord]
}

struct LedgerStatsPayload: Codable, Equatable {
    let current_round_id: UInt64
    let total_erth_burned_uerth: String
    let total_prizes_paid_uerth: String
    let total_caretaker_received_uerth: String
    let total_tickets_sold: UInt64
    let current_grand_jackpot_uerth: String
    let caretaker_option_id: UInt64?
    let caretaker_pending_uerth: String

    var totalBurnedValue: UInt64 { UInt64(total_erth_burned_uerth) ?? 0 }
    var totalPrizesValue: UInt64 { UInt64(total_prizes_paid_uerth) ?? 0 }
    var totalCaretakerValue: UInt64 { UInt64(total_caretaker_received_uerth) ?? 0 }
    var caretakerPendingValue: UInt64 { UInt64(caretaker_pending_uerth) ?? 0 }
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
    let dealer_tip_bps: UInt16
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
    var dealerTipValue: UInt64 { (totalPoolValue * UInt64(dealer_tip_bps)) / 10_000 }

    func multiplierText(for lane: DerbyLaneView) -> String {
        let netDist = totalPoolValue > dealerTipValue ? totalPoolValue - dealerTipValue : totalPoolValue
        guard netDist > 0 else { return "—" }
        let laneStake = lane.poolValue
        guard laneStake > 0 else { return "OPEN" }
        let mult = Double(netDist) / Double(laneStake)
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
    let priceUerth: UInt64
    let burnBps: Int
    let burnUerth: UInt64
    let owned: Bool
    let isNextToBuy: Bool

    var anmlLabel: String {
        ZooFormat.anmlMultiple(bps: anmlMultipleBps)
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

    /// Exact doubling pricing matching the CosmWasm contract (`2^(k-1)`).
    static func steppedTier(basePriceUerth: UInt64, ticketIndex: Int) -> (anmlMultipleBps: UInt64, priceUerth: UInt64) {
        let shift = UInt64(max(0, min(20, ticketIndex - 1)))
        let mult = UInt64(1) << shift
        let multBps = mult.multipliedReportingOverflow(by: 10_000).partialValue
        let price = basePriceUerth.multipliedReportingOverflow(by: mult).partialValue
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
