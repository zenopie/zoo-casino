import Foundation
import UIKit

/// Deep-link client for hooking Zoo Casino up to Earth Wallet on iOS.
///
/// Protocol (`earthwallet://v1/...` -> callback `zoocasino://wallet-cb`):
/// - `connect`: requests read-only handle, shielded address, and balances.
/// - `enter_lottery`: asks Earth Wallet to generate a fresh blind shielded payout note,
///   show Face ID confirmation, and broadcast `MsgExecuteContract`.
/// - `vote_caretaker`: jumps straight to Earth Wallet's Caretaker Fund tab.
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
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
        ])
    }

    func makeSyncURL() -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        return buildURL(action: "sync", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
        ])
    }

    func makeEnterLotteryURL(
        contract: String,
        roundID: UInt64,
        handle: String,
        tier: EscalatorTier,
        quantity: Int = 1,
        totalAmountUanml: UInt64? = nil,
        totalBurnUanml: UInt64? = nil
    ) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let qty = max(1, quantity)
        let amount = totalAmountUanml ?? tier.priceUanml
        let burn = totalBurnUanml ?? tier.burnUanml
        return buildURL(action: "enter_lottery", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "round_id": String(roundID),
            "handle": handle,
            "ticket_index": String(tier.ticketIndex),
            "quantity": String(qty),
            "anml_multiple_bps": String(tier.anmlMultipleBps),
            "amount_uanml": String(amount),
            "burn_uanml": String(burn),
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

    func makeEnterDerbyURL(contract: String, raceID: UInt64, handle: String, lane: UInt8, betIndex: Int, priceUanml: UInt64) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        return buildURL(action: "enter_derby", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "race_id": String(raceID),
            "handle": handle,
            "lane": String(lane),
            "bet_index": String(betIndex),
            "amount_uanml": String(priceUanml),
        ])
    }

    func makeSettleDerbyURL(contract: String, raceID: UInt64, drandRound: UInt64, signatureHex: String) -> URL? {
        let nonce = UUID().uuidString.prefix(12).lowercased()
        pendingStateNonce = nonce
        let msg = "{\"settle_derby\":{\"drand_round\":\(drandRound),\"signature_hex\":\"\(signatureHex)\"}}"
        return buildURL(action: "execute_contract", params: [
            "app": Self.appName,
            "callback": Self.callbackURL,
            "state": nonce,
            "contract": contract,
            "title": "Settle Zoo Derby #\(raceID)",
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
        case connected(WalletSession)
        case synced(WalletSession)
        case revoked
        case ticketSubmitted(txHash: String, roundID: UInt64, ticketIndex: Int, shieldedErthUerth: UInt64?, shieldedAnmlUanml: UInt64?)
        case contractExecuted(action: String, txHash: String, shieldedErthUerth: UInt64?, shieldedAnmlUanml: UInt64?)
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

        // Verify CSRF state nonce if one was initiated in this session (allow unsolicited pushes from Earth Wallet's Connections menu when state is empty).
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

        switch action {
        case "connect", "sync":
            let session = WalletSession(
                handle: params["handle"] ?? "",
                registered: params["registered"] == "1",
                address: params["address"] ?? "",
                shieldedAddress: params["shielded_address"] ?? "",
                publicErthUerth: 0,
                shieldedErthUerth: updatedErth ?? 0,
                shieldedAnmlUanml: updatedAnml ?? 0,
                isSandboxDemo: false
            )
            return action == "sync" ? .synced(session) : .connected(session)

        case "enter_lottery":
            let txHash = params["txhash"] ?? ""
            let roundID = UInt64(params["round_id"] ?? "") ?? 0
            let ticketIndex = Int(params["ticket_index"] ?? "") ?? 1
            return .ticketSubmitted(
                txHash: txHash,
                roundID: roundID,
                ticketIndex: ticketIndex,
                shieldedErthUerth: updatedErth,
                shieldedAnmlUanml: updatedAnml
            )

        case "execute_contract", "enter_derby":
            return .contractExecuted(
                action: action,
                txHash: params["txhash"] ?? "",
                shieldedErthUerth: updatedErth,
                shieldedAnmlUanml: updatedAnml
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
