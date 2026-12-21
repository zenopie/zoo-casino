import CryptoKit
import SwiftUI

// MARK: - On-Device Provably Fair Verifier (mirrors contract/src/drand.rs & contract.rs)

struct DrawVerificationResult: Equatable {
    let jackpotHitRoll: UInt64
    let jackpotWon: Bool
    let jackpotTicketID: UInt64?
    let weeklyMainTicketID: UInt64
    let weeklyMiniTicketIDs: [UInt64]
    let matchesOnChain: Bool?
}

enum FairnessVerifier {
    static let quicknetPubKeyPrefix = "83cf0f28…ece45a"
    static let maxLuckyMiniWinners = 5

    /// Exact port of `contract/src/drand.rs::derive_uniform_u64` (rejection sampling, zero modulo bias).
    static func deriveUniformUInt64(seed: Data, label: String, counter: UInt64, bound: UInt64) -> UInt64 {
        precondition(bound > 0)
        var attempt: UInt64 = 0
        let zone = UInt64.max - (UInt64.max % bound)
        let labelBytes = Data(label.utf8)

        while true {
            var hasher = SHA256()
            hasher.update(data: seed)
            hasher.update(data: labelBytes)
            var ctrBE = counter.bigEndian
            hasher.update(data: Data(bytes: &ctrBE, count: 8))
            var attBE = attempt.bigEndian
            hasher.update(data: Data(bytes: &attBE, count: 8))
            let digest = Array(hasher.finalize())

            var val: UInt64 = 0
            for i in 0 ..< 8 {
                val = (val << 8) | UInt64(digest[i])
            }
            if val < zone {
                return val % bound
            }
            attempt &+= 1
        }
    }

    static func hexToData(_ hex: String) -> Data? {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "0x", with: "")
        guard clean.count == 64 else { return nil }
        var out = Data(capacity: 32)
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let byte = UInt8(clean[idx ..< next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }

    static func compute(
        seedHex: String,
        roundID: UInt64,
        totalTickets: UInt64,
        oddsDenom: UInt64 = 50,
        expectedWinners: [WinnerRecord]? = nil
    ) -> DrawVerificationResult? {
        guard totalTickets > 0, let seed = hexToData(seedHex) else { return nil }
        let denom = max(oddsDenom, 1)
        let hitRoll = deriveUniformUInt64(seed: seed, label: "zoo-jackpot-hit", counter: roundID, bound: denom)
        let jpWon = hitRoll < min(totalTickets, denom)
        let jpTicket: UInt64? = jpWon
            ? deriveUniformUInt64(seed: seed, label: "zoo-jackpot-winner", counter: roundID, bound: totalTickets)
            : nil

        let mainTicket = deriveUniformUInt64(seed: seed, label: "zoo-weekly-main", counter: roundID, bound: totalTickets)
        let miniSlots = min(Int(totalTickets > 0 ? totalTickets - 1 : 0), maxLuckyMiniWinners)
        var chosen: Set<UInt64> = [mainTicket]
        var minis: [UInt64] = []
        var ctr: UInt64 = 0
        while minis.count < miniSlots && ctr < 64 {
            let cand = deriveUniformUInt64(seed: seed, label: "zoo-weekly-mini", counter: ctr, bound: totalTickets)
            ctr += 1
            if chosen.insert(cand).inserted {
                minis.append(cand)
            }
        }

        var matches: Bool? = nil
        if let expected = expectedWinners {
            let expectedMain = expected.first(where: { $0.prize_tier.localizedCaseInsensitiveContains("weekly") || $0.prize_tier.localizedCaseInsensitiveContains("main") })?.ticket_id
            let expectedJP = expected.first(where: { $0.prize_tier == "Grand Jackpot" })?.ticket_id
            let expectedMinis = expected
                .filter { $0.prize_tier.localizedCaseInsensitiveContains("mini") || $0.prize_tier.localizedCaseInsensitiveContains("lucky") }
                .map(\.ticket_id)
            let mainOK = expectedMain == nil || expectedMain == mainTicket
            let jpOK = expectedJP == nil || expectedJP == jpTicket
            let miniOK = expectedMinis.isEmpty || Set(expectedMinis) == Set(minis)
            matches = mainOK && jpOK && miniOK
        }

        return DrawVerificationResult(
            jackpotHitRoll: hitRoll,
            jackpotWon: jpWon,
            jackpotTicketID: jpTicket,
            weeklyMainTicketID: mainTicket,
            weeklyMiniTicketIDs: minis,
            matchesOnChain: matches
        )
    }

    static func verify(draw: RoundSnapshot, oddsDenom: UInt64 = 50) -> DrawVerificationResult? {
        guard let seedHex = draw.randomness_hex else { return nil }
        return compute(
            seedHex: seedHex,
            roundID: draw.round_id,
            totalTickets: draw.total_tickets,
            oddsDenom: oddsDenom,
            expectedWinners: draw.winners
        )
    }
}

/// The Ledger — Lifetime ERTH Burn Counter, Lottery Math, Provable Fairness, and Connection Settings.
struct LedgerScreen: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var lcdInput: String = ""
    @State private var indexerInput: String = ""
    @State private var contractInput: String = ""
    @State private var caretakerOptionInput: String = ""
    @State private var savedToast: Bool = false

    // Interactive Provably Fair Verifier
    @State private var showVerifier: Bool = false
    @State private var verifySeed: String = ""
    @State private var verifyRound: String = "1"
    @State private var verifyTickets: String = "10"
    @State private var verifyOdds: String = "50"

    private var liveVerification: DrawVerificationResult? {
        guard let r = UInt64(verifyRound),
              let t = UInt64(verifyTickets),
              let o = UInt64(verifyOdds) else { return nil }
        return FairnessVerifier.compute(seedHex: verifySeed, roundID: r, totalTickets: t, oddsDenom: o)
    }

    var body: some View {
        ZStack {
            SalonTheme.obsidianBackdrop.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Text("THE LEDGER")
                            .font(SalonTheme.displaySerif(22, weight: .semibold))
                            .tracking(2.4)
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

                // Permanent Burn Hero Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Image(systemName: "flame.fill")
                            .foregroundStyle(SalonTheme.oxbloodBright)
                        Text("ERTH BURNED")
                            .font(SalonTheme.smallCaps(9.5, weight: .semibold))
                            .tracking(1.8)
                            .foregroundStyle(SalonTheme.gold)
                        Spacer()
                        Text("10%")
                            .font(SalonTheme.mono(10.5, weight: .semibold))
                            .foregroundStyle(SalonTheme.stone)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(ZooFormat.erthWhole(store.ledgerStats.totalBurnedValue))
                            .font(SalonTheme.displaySerif(40, weight: .medium))
                            .foregroundStyle(SalonTheme.ivory)
                        Text("ERTH")
                            .font(SalonTheme.displaySerif(16, weight: .regular))
                            .foregroundStyle(SalonTheme.oxbloodBright)
                    }

                    SalonDivider()

                    HStack {
                        statPair("PRIZES PAID", "\(ZooFormat.anml(store.ledgerStats.totalPrizesValue)) ANML")
                        Spacer()
                        statPair("TICKETS", "\(store.ledgerStats.total_tickets_sold)")
                    }
                }
                .padding(18)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(SalonTheme.oxblood.opacity(0.65), lineWidth: 0.9)
                )

                // Lottery Math Card
                lotteryMathCard

                // Provably Fair & On-Device Verifier Card
                provablyFairCard

                // Chain & Contract Connection Settings
                VStack(alignment: .leading, spacing: 14) {
                    Text("CONNECTION")
                        .font(SalonTheme.smallCaps(10, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(SalonTheme.gold)

                    inputField("LCD", text: $lcdInput, placeholder: "https://lcd.erth.network")
                    inputField("Privacy Indexer", text: $indexerInput, placeholder: "https://api.erth.network")
                    inputField("Contract", text: $contractInput, placeholder: "earth1…")
                    inputField("Caretaker Option", text: $caretakerOptionInput, placeholder: "2", keyboard: .numberPad)

                    SalonOutlineButton(
                        title: savedToast ? "Saved" : "Save",
                        icon: savedToast ? "checkmark" : "arrow.triangle.2.circlepath"
                    ) {
                        var updated = store.config
                        updated.lcdBaseURL = lcdInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.indexerBaseURL = indexerInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.contractAddress = contractInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.caretakerOptionID = UInt64(caretakerOptionInput.trimmingCharacters(in: .whitespacesAndNewlines))
                        store.saveConfig(updated)
                        withAnimation { savedToast = true }
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            withAnimation { savedToast = false }
                        }
                    }
                }
                .padding(18)
                .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
                )

                Spacer(minLength: 28)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            }
            .refreshable {
                await store.refresh()
            }
            .onAppear {
                lcdInput = store.config.lcdBaseURL
                indexerInput = store.config.indexerBaseURL
                contractInput = store.config.contractAddress
                caretakerOptionInput = store.config.caretakerOptionID.map(String.init) ?? ""
                if let latest = store.recentDraws.first, let seed = latest.randomness_hex {
                    verifySeed = seed
                    verifyRound = String(latest.round_id)
                    verifyTickets = String(max(latest.total_tickets, 1))
                }
            }
        }
    }

    // MARK: - Lottery Math Card

    private var lotteryMathCard: some View {
        let round = store.currentRound
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("LOTTERY MATH")
                    .font(SalonTheme.smallCaps(10, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("ON-CHAIN")
                    .font(SalonTheme.mono(9.5, weight: .semibold))
                    .foregroundStyle(SalonTheme.emeraldAccent)
            }

            mathRow("Ticket Price", "#1 FREE · then 1 · 2 · 3 · 4… ANML")
            mathRow("Your Win Share", "your tickets / total tickets")
            mathRow("Jackpot Trigger", "min(tickets, N) / N   [N = max(50, humans)]")

            SalonDivider()

            VStack(alignment: .leading, spacing: 10) {
                splitBarRow(
                    title: "ALL PAID TICKETS",
                    burnPct: 10.0,
                    jackpotPct: 70.0,
                    weeklyPct: 20.0
                )
                splitBarRow(
                    title: "CARETAKER",
                    burnPct: 0.0,
                    jackpotPct: 80.0,
                    weeklyPct: 20.0
                )
            }

            HStack(spacing: 12) {
                legendDot(SalonTheme.oxbloodBright, "Burn (10%)")
                legendDot(SalonTheme.gold, "Jackpot (70%)")
                legendDot(SalonTheme.emeraldAccent, "Minis (20%)")
            }
            .padding(.top, 2)

            SalonDivider()

            mathRow("Mini Prizes", "60% Main · 40% split (up to 5)")
            mathRow("Round \(round.round_id) Tickets", "\(round.total_tickets) across \(round.unique_humans) humans")
        }
        .padding(18)
        .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(SalonTheme.goldDim.opacity(0.55), lineWidth: 0.7)
        )
    }

    // MARK: - Provably Fair Card

    private var provablyFairCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(SalonTheme.emeraldAccent)
                Text("PROVABLY FAIR")
                    .font(SalonTheme.smallCaps(10, weight: .semibold))
                    .tracking(1.8)
                    .foregroundStyle(SalonTheme.gold)
                Spacer()
                Text("BLS12-381")
                    .font(SalonTheme.mono(9.5, weight: .semibold))
                    .foregroundStyle(SalonTheme.stone)
            }

            mathRow("Beacon", "drand Quicknet (3s · ends_at + 60s)")
            mathRow("Round \(store.currentRound.round_id) Target", "drand #\(store.currentRound.target_drand_round)")
            mathRow("Quicknet PubKey", FairnessVerifier.quicknetPubKeyPrefix)
            mathRow("Seed", "SHA-256(48B BLS signature)")
            mathRow("Sampling", "Rejection-sampled u64 (zero bias)")

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showVerifier.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: "cpu")
                        .font(.system(size: 12))
                    Text(showVerifier ? "Hide Local Verifier" : "Verify Draw Locally")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Image(systemName: showVerifier ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(SalonTheme.goldLight)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(SalonTheme.obsidianElevated, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(SalonTheme.gold.opacity(0.35), lineWidth: 0.7)
                )
            }
            .buttonStyle(.plain)

            if showVerifier {
                VStack(alignment: .leading, spacing: 10) {
                    inputField("Randomness Seed (64-hex SHA-256)", text: $verifySeed, placeholder: "64 hex chars…", keyboard: .asciiCapable)
                    HStack(spacing: 8) {
                        inputField("Round", text: $verifyRound, placeholder: "1", keyboard: .numberPad)
                        inputField("Tickets", text: $verifyTickets, placeholder: "10", keyboard: .numberPad)
                        inputField("Odds N", text: $verifyOdds, placeholder: "50", keyboard: .numberPad)
                    }

                    if let res = liveVerification {
                        VStack(alignment: .leading, spacing: 6) {
                            mathRow(
                                "Jackpot Roll",
                                "\(res.jackpotHitRoll) / \(verifyOdds) → \(res.jackpotWon ? "HIT" : "ROLLOVER")",
                                valueColor: res.jackpotWon ? SalonTheme.goldLight : SalonTheme.stone
                            )
                            if let jp = res.jackpotTicketID {
                                mathRow("Jackpot Ticket", "#\(jp)", valueColor: SalonTheme.goldLight)
                            }
                            mathRow("Weekly Main", "Ticket #\(res.weeklyMainTicketID)", valueColor: SalonTheme.emeraldAccent)
                            if !res.weeklyMiniTicketIDs.isEmpty {
                                mathRow(
                                    "Lucky Minis",
                                    res.weeklyMiniTicketIDs.map { "#\($0)" }.joined(separator: ", "),
                                    valueColor: SalonTheme.ivory
                                )
                            }
                        }
                        .padding(12)
                        .background(SalonTheme.obsidian, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(SalonTheme.emeraldAccent.opacity(0.45), lineWidth: 0.7)
                        )
                    } else if !verifySeed.isEmpty {
                        Text("Enter a valid 64-character hex seed and ticket count > 0.")
                            .font(.system(size: 11))
                            .foregroundStyle(SalonTheme.stone)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(18)
        .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
        )
    }

    private func mathRow(_ label: String, _ value: String, valueColor: Color = SalonTheme.ivory) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(SalonTheme.stone)
            Spacer()
            Text(value)
                .font(SalonTheme.mono(11.5, weight: .medium))
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
        }
    }

    private func splitBarRow(title: String, burnPct: Double, jackpotPct: Double, weeklyPct: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                    .font(SalonTheme.smallCaps(9, weight: .semibold))
                    .tracking(1.3)
                    .foregroundStyle(SalonTheme.ash)
                Spacer()
                Text(
                    burnPct > 0
                        ? String(format: "%.0f%% · %.2g%% · %.2g%%", burnPct, jackpotPct, weeklyPct)
                        : String(format: "%.0f%% · %.0f%%", jackpotPct, weeklyPct)
                )
                .font(SalonTheme.mono(10.5))
                .foregroundStyle(SalonTheme.stone)
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    if burnPct > 0 {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(SalonTheme.oxbloodBright)
                            .frame(width: max(4, geo.size.width * (burnPct / 100.0) - 2))
                    }
                    RoundedRectangle(cornerRadius: 3)
                        .fill(SalonTheme.gold)
                        .frame(width: max(4, geo.size.width * (jackpotPct / 100.0) - 2))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(SalonTheme.emeraldAccent)
                }
            }
            .frame(height: 6)
        }
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(SalonTheme.stone)
        }
    }

    private func statPair(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(SalonTheme.smallCaps(8.5, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(SalonTheme.ash)
            Text(value)
                .font(SalonTheme.tabular(14, weight: .semibold))
                .foregroundStyle(SalonTheme.goldLight)
        }
    }

    private func inputField(
        _ label: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .URL
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(SalonTheme.stone)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(keyboard)
                .font(SalonTheme.mono(12))
                .foregroundStyle(SalonTheme.ivory)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(SalonTheme.obsidian, in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(SalonTheme.obsidianHairline, lineWidth: 0.8)
                )
        }
    }
}
