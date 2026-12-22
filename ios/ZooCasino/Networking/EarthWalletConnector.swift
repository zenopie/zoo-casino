import Foundation
import UIKit

/// Deep-link client for connecting Zoo Casino to Earth Wallet (`earth-3`) on iOS.
///
/// Protocol (`earthwallet://v1/...` -> callback `zoocasino://wallet-cb`):
/// - `connect?scope=fvk`: requests read-only handle, shielded address, initial balances,
///   and the user's Orchard-grade Full Viewing Key (`erthfvk1...`) for direct zero-app-switch
///   balance scanning via `EarthViewScanner`.
/// - `execute_contract_private`: executes `PrivateEnterRound`, `SweepCaretaker`, and
///   `SettleRound` anonymously via `MsgExecuteContractPrivate` (paying gas from shielded ERTH,
///   never requiring transparent ERTH). `PrivateEnterRound` attaches generalized
///   `VerifyMembership` (`AppScope` / `AppSignal`) proofs and a blind v2 payout note.
/// - `vote_caretaker`: jumps straight to Earth Wallet's Caretaker Fund allocation screen.
@MainActor
final class EarthWalletConnector {
    static let callbackURL = "zoocasino://wallet-cb"
    static let appName = "Zoo Casino"

    private(set) var pendingStateNonce: String?

    var isEarthWalletInstalled: Bool {
        guard let probe = URL(string: "earthwallet://v1/connect") else { return false }
        return UIApplication.shared.canOpenURL(probe)
    }

    func makeConnectURL() -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        return buildURL(action: "connect", params: [
            "scope": "fvk",
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
        ])
    }

    /// Builds an `earthwallet://v1/execute_contract_private` deep link for 100% anonymous
    /// `PrivateEnterRound`, attaching generalized app-scoped membership proof requests
    /// (`zoo:round:<round_id>:ticket:<ticket_index>`) and a locally encrypted blind v2 payout note.
    func makeEnterLotteryURL(
        contract: String,
        roundID: UInt64,
        roundStartedAt: UInt64,
        tiers: [EscalatorTier],
        totalAmountUanml: UInt64,
        recipientOwnerPK: EarthFr,
        recipientEkPub: Data
    ) throws -> URL? {
        guard !tiers.isEmpty, let firstTier = tiers.first else { return nil }
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let qty = tiers.count

        let payout = try EarthNoteCipher.makeBlindPayoutWithPC(
            toOwnerPK: recipientOwnerPK,
            ekPub: recipientEkPub,
            memo: "Zoo Casino R\(roundID)"
        )
        let maxPredecessor: UInt64 = roundStartedAt >= 86_400 ? roundStartedAt - 86_400 : 0

        var entries: [[String: Any]] = []
        var membershipRequests: [[String: Any]] = []
        entries.reserveCapacity(qty)
        membershipRequests.reserveCapacity(qty)

        var roundBE = roundID.bigEndian
        let roundBytes = Data(bytes: &roundBE, count: 8)

        for (idx, tier) in tiers.enumerated() {
            let ticketIdx = UInt32(tier.ticketIndex)
            entries.append([
                "ticket_index": ticketIdx,
                "root": "{{PROOF_\(idx)_ROOT}}",
                "nullifier": "{{PROOF_\(idx)_NULLIFIER}}",
                "proof": "{{PROOF_\(idx)_PROOF}}",
            ])

            let appScope = Data("zoo:round:\(roundID):ticket:\(ticketIdx)".utf8)
            var idxBE = ticketIdx.bigEndian
            var signal = Data()
            signal.reserveCapacity(8 + 4 + 32 + 177)
            signal.append(roundBytes)
            signal.append(Data(bytes: &idxBE, count: 4))
            signal.append(payout.pcData)
            signal.append(payout.ciphertextData)

            membershipRequests.append([
                "app_scope_b64": appScope.base64EncodedString(),
                "signal_b64": signal.base64EncodedString(),
                "max_activation": UInt64(0),
                "max_predecessor": maxPredecessor,
            ])
        }

        let msgObj: [String: Any] = [
            "private_enter_round": [
                "entries": entries,
                "payout_pc": payout.pcData.base64EncodedString(),
                "payout_ciphertext": payout.ciphertextData.base64EncodedString(),
            ]
        ]
        let msgData = try JSONSerialization.data(withJSONObject: msgObj, options: [.sortedKeys])
        guard let msgJSON = String(data: msgData, encoding: .utf8) else { return nil }

        let proofsData = try JSONSerialization.data(withJSONObject: membershipRequests, options: [.sortedKeys])
        guard let proofsJSON = String(data: proofsData, encoding: .utf8) else { return nil }

        // Each on-chain VerifyMembership call charges 2,000,000 gas; reserve 1,000,000 for wasm + vault swap.
        let wasmGasLimit = min(UInt64(10_000_000), UInt64(1_000_000) + UInt64(qty) * UInt64(2_500_000))

        let title: String
        if totalAmountUanml == 0 {
            title = "Claim Free Ticket #\(firstTier.ticketIndex)"
        } else if qty == 1 {
            title = "Buy Ticket #\(firstTier.ticketIndex) · \(ZooFormat.anml(totalAmountUanml)) ANML"
        } else {
            title = "Buy \(qty) Tickets · \(ZooFormat.anml(totalAmountUanml)) ANML"
        }

        return buildURL(action: "execute_contract_private", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "title": title,
            "denom": "uanml",
            "amount": String(totalAmountUanml),
            "wasm_gas_limit": String(wasmGasLimit),
            "membership_proofs": proofsJSON,
            "msg": msgJSON,
        ])
    }

    func makeVoteCaretakerURL(optionID: UInt64?) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        var params = [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
        ]
        if let optionID {
            params["option_id"] = String(optionID)
        }
        return buildURL(action: "vote_caretaker", params: params)
    }

    func makeSweepCaretakerURL(contract: String) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let msg = "{\"sweep_caretaker\":{}}"
        return buildURL(action: "execute_contract_private", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "title": "Claim Caretaker Rewards",
            "denom": "uanml",
            "amount": "0",
            "wasm_gas_limit": "1500000",
            "msg": msg,
        ])
    }

    func makeSettleLotteryURL(contract: String, roundID: UInt64, drandRound: UInt64, signatureHex: String) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let msg = "{\"settle_round\":{\"drand_round\":\(drandRound),\"signature_hex\":\"\(signatureHex)\"}}"
        return buildURL(action: "execute_contract_private", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "title": "Settle Lottery Round #\(roundID)",
            "denom": "uanml",
            "amount": "0",
            "wasm_gas_limit": "3000000",
            "msg": msg,
        ])
    }

    @discardableResult
    func open(_ url: URL?) -> Bool {
        guard let url else { return false }
        UIApplication.shared.open(url)
        return true
    }

    enum CallbackResult: Equatable {
        case connected(session: WalletSession, fvk: String?)
        case privateContractExecuted(txHash: String, shieldedErthUerth: UInt64?, shieldedAnmlUanml: UInt64?, fvk: String?)
        case contractExecuted(action: String, txHash: String, shieldedErthUerth: UInt64?, shieldedAnmlUanml: UInt64?, fvk: String?)
        case revoked
        case cancelled(action: String)
        case error(message: String)
    }

    func handleCallback(_ url: URL) -> CallbackResult? {
        guard url.scheme?.lowercased() == "zoocasino" else { return nil }
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let params = Dictionary(
            (comps.queryItems ?? []).compactMap { item -> (String, String)? in
                guard let v = item.value else { return nil }
                return (item.name, v)
            },
            uniquingKeysWith: { _, latest in latest }
        )

        // Verify CSRF state nonce if one was initiated in this session.
        if let expected = pendingStateNonce, let got = params["state"], !got.isEmpty, got != expected {
            return .error(message: "Wallet response state mismatch. Please retry.")
        }
        pendingStateNonce = nil

        let status = params["status"] ?? ""
        let action = params["action"] ?? ""

        if status == "revoked" {
            return .revoked
        }
        if status == "cancelled" {
            return .cancelled(action: action)
        }
        if status == "error" {
            return .error(message: params["error"] ?? "Transaction declined in Earth Wallet.")
        }
        guard status == "ok" else { return nil }

        let updatedErth = params["shielded_erth_uerth"].flatMap(UInt64.init)
        let updatedAnml = params["shielded_anml_uanml"].flatMap(UInt64.init)

        // Validate viewing key if returned by Earth Wallet.
        let rawFvk = params["fvk"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        var validatedFvk: String? = nil
        var derivedShieldedAddr = params["shielded_address"] ?? ""
        if let rawFvk, !rawFvk.isEmpty, let decoded = try? EarthFullViewingKey.decode(rawFvk) {
            validatedFvk = rawFvk
            if derivedShieldedAddr.isEmpty {
                derivedShieldedAddr = decoded.shieldedAddress
            }
        }

        switch action {
        case "connect", "sync":
            let session = WalletSession(
                handle: params["handle"] ?? "",
                registered: params["registered"] == "1",
                address: params["address"] ?? "",
                shieldedAddress: derivedShieldedAddr,
                shieldedErthUerth: updatedErth ?? 0,
                shieldedAnmlUanml: updatedAnml ?? 0,
                hasViewingKey: validatedFvk != nil,
                lastScannedHeight: nil,
                lastScannedAt: nil,
                isSandboxDemo: false
            )
            return .connected(session: session, fvk: validatedFvk)

        case "execute_contract_private":
            return .privateContractExecuted(
                txHash: params["txhash"] ?? "",
                shieldedErthUerth: updatedErth,
                shieldedAnmlUanml: updatedAnml,
                fvk: validatedFvk
            )

        case "execute_contract":
            return .contractExecuted(
                action: action,
                txHash: params["txhash"] ?? "",
                shieldedErthUerth: updatedErth,
                shieldedAnmlUanml: updatedAnml,
                fvk: validatedFvk
            )

        default:
            return nil
        }
    }

    private func buildURL(action: String, params: [String: String]) -> URL? {
        var comps = URLComponents()
        comps.scheme = "earthwallet"
        comps.host = "v1"
        comps.path = "/\(action)"
        comps.queryItems = params.sorted(by: { $0.key < $1.key }).map {
            URLQueryItem(name: $0.key, value: $0.value)
        }
        return comps.url
    }
}
