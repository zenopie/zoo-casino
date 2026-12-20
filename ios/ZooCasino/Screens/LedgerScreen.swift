import SwiftUI

/// The Ledger — Lifetime ERTH Burn Counter, Provable Fairness, and Contract/Node Settings.
struct LedgerScreen: View {
    @Environment(CasinoStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var lcdInput: String = ""
    @State private var contractInput: String = ""
    @State private var caretakerOptionInput: String = ""
    @State private var savedToast: Bool = false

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
                        Text("10% · 15%")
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
                        statPair("PRIZES PAID", "\(ZooFormat.erthWhole(store.ledgerStats.totalPrizesValue)) ERTH")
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

                // Compact Fairness Chips
                HStack(spacing: 8) {
                    fairChip("drand BLS")
                    fairChip("Shielded ERTH")
                    fairChip("1 Human PoP")
                }

                // Chain & Contract Connection Settings
                VStack(alignment: .leading, spacing: 14) {
                    Text("CONNECTION")
                        .font(SalonTheme.smallCaps(10, weight: .semibold))
                        .tracking(1.8)
                        .foregroundStyle(SalonTheme.gold)

                    inputField("LCD", text: $lcdInput, placeholder: "https://lcd.erth.network")
                    inputField("Contract", text: $contractInput, placeholder: "earth1…")
                    inputField("Caretaker Option", text: $caretakerOptionInput, placeholder: "2", keyboard: .numberPad)

                    SalonOutlineButton(
                        title: savedToast ? "Saved" : "Save",
                        icon: savedToast ? "checkmark" : "arrow.triangle.2.circlepath"
                    ) {
                        var updated = store.config
                        updated.lcdBaseURL = lcdInput.trimmingCharacters(in: .whitespacesAndNewlines)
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
            .onAppear {
                lcdInput = store.config.lcdBaseURL
                contractInput = store.config.contractAddress
                caretakerOptionInput = store.config.caretakerOptionID.map(String.init) ?? ""
            }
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

    private func fairChip(_ text: String) -> some View {
        Text(text)
            .font(SalonTheme.smallCaps(10, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(SalonTheme.stone)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(SalonTheme.obsidianSurface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(SalonTheme.obsidianHairline, lineWidth: 0.7)
            )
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
