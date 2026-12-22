import Foundation

/// Configuration persisted in UserDefaults for Earth Network (`earth-3`) LCD, privacy indexer, & contract endpoints.
struct ZooConfig: Codable, Equatable {
    static let chainID = "earth-3"

    var lcdBaseURL: String = "https://lcd.erth.network"
    var indexerBaseURL: String = "https://api.erth.network"
    var contractAddress: String = "earth14hj2tavq8fpesdwxxcu44rty3hh90vhujrvcmstl4zr3txmfvw9sc2aa9c"
    var caretakerOptionID: UInt64? = 2
    var usePreviewFallback: Bool = false

    var isLiveContractConfigured: Bool {
        !contractAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static let storageKey = "zoo.casino.config.v3"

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

/// Connected Earth Wallet read-only session (no spending keys ever touch Zoo Casino).
/// The read-only Full Viewing Key (`erthfvk1...`) is stored separately in app-private Keychain.
struct WalletSession: Codable, Equatable {
    var handle: String
    var registered: Bool
    var address: String
    var shieldedAddress: String
    var shieldedErthUerth: UInt64
    var shieldedAnmlUanml: UInt64
    var hasViewingKey: Bool
    var lastScannedHeight: UInt64?
    var lastScannedAt: Date?
    var isSandboxDemo: Bool

    var displayHandle: String {
        handle.isEmpty ? (registered ? "Shielded" : "Connected") : "@\(handle)"
    }

    static let storageKey = "zoo.casino.wallet.session.v3"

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
}

struct RoundSnapshot: Codable, Identifiable, Equatable {
    var id: UInt64 { round_id }
    let round_id: UInt64
    let started_at: UInt64
    let ends_at: UInt64
    let target_drand_round: UInt64
    /// Base step price for paid tickets in uanml (1_000_000 = 1 ANML; Ticket #1 is free).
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

    var basePriceValue: UInt64 { UInt64(base_price_uanml) ?? 1_000_000 }
    var grandJackpotValue: UInt64 { UInt64(grand_jackpot_uanml) ?? 0 }
    var guaranteedPoolValue: UInt64 { UInt64(guaranteed_pool_uanml) ?? 0 }
    var roundBurnedValue: UInt64 { UInt64(round_burned_uerth) ?? 0 }
    var caretakerInflowValue: UInt64 { UInt64(caretaker_inflow_uanml) ?? 0 }
    var totalPotValue: UInt64 { grandJackpotValue &+ guaranteedPoolValue }
}

struct TicketRecord: Codable, Identifiable, Equatable {
    var id: UInt64 { ticket_id }
    let ticket_id: UInt64
    let ticket_index: UInt32
    /// ANML multiple in basis points (0 = FREE, 10_000 = 1 ANML, 20_000 = 2 ANML, ...).
    let anml_multiple_bps: UInt64
    let paid_uanml: String
    let burned_anml_uanml: String
    let entered_at: UInt64

    var paidValue: UInt64 { UInt64(paid_uanml) ?? 0 }
    var burnedValue: UInt64 { UInt64(burned_anml_uanml) ?? 0 }
    var anmlLabel: String { ZooFormat.anmlMultiple(bps: anml_multiple_bps) }
}

struct HumanTicketsPayload: Codable, Equatable {
    let round_id: UInt64
    let handle: String
    let tickets: [TicketRecord]
}

struct EncryptedTicketRecord: Codable, Equatable {
    let ticket_id: UInt64
    let ticket_index: UInt32
    let anml_multiple_bps: UInt64
    let paid_uanml: String
    let burned_anml_uanml: String
    let entered_at: UInt64
    let payout_pc: String
    let payout_ciphertext: String

    var asTicketRecord: TicketRecord {
        TicketRecord(
            ticket_id: ticket_id,
            ticket_index: ticket_index,
            anml_multiple_bps: anml_multiple_bps,
            paid_uanml: paid_uanml,
            burned_anml_uanml: burned_anml_uanml,
            entered_at: entered_at
        )
    }
}

struct RoundTicketsPayload: Codable, Equatable {
    let round_id: UInt64
    let tickets: [EncryptedTicketRecord]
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
}

struct RecentDrawsPayload: Codable, Equatable {
    let draws: [RoundSnapshot]
}

/// Menagerie naming for each ticket tier (Ticket #1 FREE, then 1, 2, 3, ... ANML).
struct EscalatorTier: Identifiable, Equatable {
    var id: Int { ticketIndex }
    let ticketIndex: Int
    /// ANML multiple in basis points (0 = FREE, 10_000 = 1 ANML, 20_000 = 2 ANML, ...).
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
        ZooBadgeSpec.forTier(ticketIndex).name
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

    /// Weekly Lottery linear pricing: Ticket #1 is FREE (0 ANML), then +1 base unit per ticket (`base * (k - 1)`).
    static func steppedTier(basePriceUanml: UInt64, ticketIndex: Int) -> (anmlMultipleBps: UInt64, priceUanml: UInt64) {
        if ticketIndex <= 1 {
            return (0, 0)
        }
        let mult = UInt64(ticketIndex - 1)
        let multBps = mult.multipliedReportingOverflow(by: 10_000).partialValue
        let price = basePriceUanml.multipliedReportingOverflow(by: mult).partialValue
        return (multBps, price)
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
