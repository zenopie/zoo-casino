import Foundation
import UIKit

/// Deep-link client for connecting Zoo Casino to Earth Wallet (`earth-3`) on iOS.
///
/// Protocol (`earthwallet://v1/...` -> callback `zoocasino://wallet-cb`):
/// - `connect?scope=fvk`: requests read-only handle, shielded address, initial balances,
///   and the user's Orchard-grade Full Viewing Key (`erthfvk1...`) for direct zero-app-switch
///   balance scanning via `EarthViewScanner`.
/// - `execute_contract_private`: executes `EnterRound` anonymously via `MsgExecuteContractPrivate`
///   with shielded ANML deposit (or `amount=0` for free Ticket #1) and a locally encrypted
///   value-blind v2 payout note.
/// - `execute_contract`: executes permissionless public contract calls (`SettleRound`, `SweepCaretaker`).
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

    /// Builds an `earthwallet://v1/execute_contract_private` deep link for `EnterRound`,
    /// encrypting a fresh blind v2 payout note to the user's shielded `ekPub`.
    func makeEnterLotteryURL(
        contract: String,
        roundID: UInt64,
        handle: String,
        tier: EscalatorTier,
        quantity: Int = 1,
        totalAmountUanml: UInt64,
        recipientEkPub: Data
    ) throws -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let qty = max(1, quantity)

        let payout = try EarthNoteCipher.makeBlindPayout(
            toEkPub: recipientEkPub,
            memo: "Zoo Casino R\(roundID)"
        )
        let msgObj: [String: Any] = [
            "enter_round": [
                "handle": handle,
                "quantity": qty,
                "payout_rho_hex": payout.rhoHex,
                "payout_rcm_hex": payout.rcmHex,
                "payout_ciphertext_hex": payout.ciphertextHex,
            ]
        ]
        let msgData = try JSONSerialization.data(withJSONObject: msgObj, options: [.sortedKeys])
        guard let msgJSON = String(data: msgData, encoding: .utf8) else { return nil }

        let title: String
        if totalAmountUanml == 0 {
            title = "Claim Free Ticket #\(tier.ticketIndex)"
        } else if qty == 1 {
            title = "Buy Ticket #\(tier.ticketIndex) · \(ZooFormat.anml(totalAmountUanml)) ANML"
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
        return buildURL(action: "execute_contract", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "title": "Claim Caretaker Rewards",
            "msg": msg,
        ])
    }

    func makeSettleLotteryURL(contract: String, roundID: UInt64, drandRound: UInt64, signatureHex: String) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let msg = "{\"settle_round\":{\"drand_round\":\(drandRound),\"signature_hex\":\"\(signatureHex)\"}}"
        return buildURL(action: "execute_contract", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "title": "Settle Lottery Round #\(roundID)",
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
