import CryptoKit
import Foundation

/// Decrypted shielded note fields relevant to FVK balance scanning.
struct EarthOpenedNote: Equatable, Sendable {
    let denom: String
    let value: UInt64
    let rho: EarthFr
    let rcm: EarthFr
    let memo: Data
}

/// Known asset ID -> denom resolver (seeded with `uerth` and `uanml`).
struct EarthAssetDenoms: Sendable {
    private var byID: [EarthFr: String] = [:]

    init(_ extra: [String] = []) {
        learn("uerth")
        learn("uanml")
        for d in extra { learn(d) }
    }

    @discardableResult
    mutating func learn(_ denom: String) -> Bool {
        guard Self.isValidDenom(denom) else { return false }
        return byID.updateValue(denom, forKey: EarthPrivacyHash.assetID(denom)) == nil
    }

    func resolve(_ asset: EarthFr) -> String {
        byID[asset] ?? ("asset/" + asset.hex)
    }

    static func isValidDenom(_ denom: String) -> Bool {
        let b = Array(denom.utf8)
        guard (3 ... 128).contains(b.count), !denom.hasPrefix("asset/") else { return false }
        func isLetter(_ c: UInt8) -> Bool { (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) }
        guard isLetter(b[0]) else { return false }
        return b.dropFirst().allSatisfy { c in
            isLetter(c) || (c >= 0x30 && c <= 0x39) || c == 0x2F || c == 0x3A || c == 0x2E || c == 0x5F || c == 0x2D
        }
    }
}

/// Note ciphertext encryption (v2 blind for lottery payouts) and trial decryption
/// (v1 217B + v2 blind 177B + open mints), matching `EarthCore/Privacy/NoteCipher.swift`
/// bit for bit.
enum EarthNoteCipher {
    static let v1Version: UInt8 = 1
    static let v2BlindVersion: UInt8 = 2
    static let memoBytes = 64

    static let v1PlaintextBytes = 1 + 32 + 8 + 32 + 32 + memoBytes // 169
    static let v1CiphertextBytes = 32 + v1PlaintextBytes + 16      // 217

    static let v2PlaintextBytes = 1 + 32 + 32 + memoBytes          // 129
    static let v2CiphertextBytes = 32 + v2PlaintextBytes + 16      // 177

    private static let v1Salt = Data("earth.note.v1".utf8)
    private static let v2Salt = Data("earth.note.v2".utf8)
    private static let zeroNonce = try! ChaChaPoly.Nonce(data: Data(count: 12))

    enum Error: Swift.Error {
        case badKey
        case lowOrderPoint
        case memoTooLong
    }

    // MARK: - v2 Blind Encryption (for Lottery Payout Notes)

    /// Encrypts a fresh value-blind v2 payout note `(rho, rcm, memo)` to `ekPub` (177 bytes).
    /// The Zoo Casino contract computes `payout_pc = Poseidon2(TAG_PC, owner_pk, rho, rcm)`
    /// on-chain and mints the shielded ANML payout directly to the winner's balance.
    static func encryptBlind(rho: EarthFr, rcm: EarthFr, memo: Data = Data(), toEkPub ekPub: Data) throws -> Data {
        guard ekPub.count == 32 else { throw Error.badKey }
        let clippedMemo = memo.count <= memoBytes ? memo : Data(memo.prefix(memoBytes))
        let pt = Data([v2BlindVersion]) + rho.bytes + rcm.bytes + clippedMemo + Data(count: memoBytes - clippedMemo.count)
        let esk = Curve25519.KeyAgreement.PrivateKey()
        let epk = esk.publicKey.rawRepresentation
        let key = try deriveKey(esk: esk, peer: ekPub, salt: v2Salt, info: epk)
        let box = try ChaChaPoly.seal(pt, using: key, nonce: zeroNonce, authenticating: Data())
        return epk + box.ciphertext + box.tag
    }

    /// Generates a fresh blind v2 payout triple `(rhoHex, rcmHex, ciphertextHex)` for legacy `EnterRound`.
    static func makeBlindPayout(toEkPub ekPub: Data, memo: String) throws -> (rhoHex: String, rcmHex: String, ciphertextHex: String) {
        let rho = EarthFr.randomField()
        let rcm = EarthFr.randomField()
        let ct = try encryptBlind(rho: rho, rcm: rcm, memo: Data(memo.utf8), toEkPub: ekPub)
        let ctHex = ct.map { String(format: "%02x", $0) }.joined()
        return (rho.hex, rcm.hex, ctHex)
    }

    /// Generates a fresh blind v2 payout commitment `(pcData: 32B, ciphertextData: 177B)` for
    /// 100% anonymous `PrivateEnterRound`, binding `pc = Poseidon2(TAG_PC, ownerPK, rho, rcm)`.
    static func makeBlindPayoutWithPC(
        toOwnerPK ownerPK: EarthFr,
        ekPub: Data,
        memo: String
    ) throws -> (pcData: Data, ciphertextData: Data) {
        let rho = EarthFr.randomField()
        let rcm = EarthFr.randomField()
        let pc = EarthPrivacyHash.pc(ownerPK: ownerPK, rho: rho, rcm: rcm)
        let ct = try encryptBlind(rho: rho, rcm: rcm, memo: Data(memo.utf8), toEkPub: ekPub)
        return (pc.bytes, ct)
    }

    // MARK: - Trial Decryption (v1 217B, v2 177B, Open Mint 0B)

    /// Trial-decrypts a v1 (217-byte) note ciphertext using `ek` and verifies `cm`.
    static func tryDecryptV1(
        _ ct: Data,
        cm: EarthFr,
        ek: Curve25519.KeyAgreement.PrivateKey,
        ownerPK: EarthFr,
        denoms: EarthAssetDenoms
    ) -> EarthOpenedNote? {
        guard ct.count == v1CiphertextBytes else { return nil }
        let c = Data(ct)
        let epk = c.prefix(32)
        guard let key = try? deriveKey(esk: ek, peer: epk, salt: v1Salt, info: epk + cm.bytes),
              let pt = try? openBox(c.suffix(from: 32), key: key),
              pt.count == v1PlaintextBytes
        else { return nil }

        let p = [UInt8](pt)
        guard p[0] == v1Version else { return nil }
        guard let asset = try? EarthFr(bytes: Data(p[1 ..< 33])) else { return nil }
        var value: UInt64 = 0
        for b in p[33 ..< 41] { value = (value << 8) | UInt64(b) }
        guard let rho = try? EarthFr(bytes: Data(p[41 ..< 73])),
              let rcm = try? EarthFr(bytes: Data(p[73 ..< 105]))
        else { return nil }

        let pc = EarthPrivacyHash.pc(ownerPK: ownerPK, rho: rho, rcm: rcm)
        guard EarthPrivacyHash.cm(asset: asset, value: value, pc: pc) == cm else { return nil }

        let memo = trimMemo(Array(p[105 ..< 169]))
        return EarthOpenedNote(denom: denoms.resolve(asset), value: value, rho: rho, rcm: rcm, memo: memo)
    }

    /// Trial-decrypts a blind v2 payout ciphertext (177B) stored on a Zoo Casino
    /// ticket using the user's FVK `ek` and verifies `payoutPC == Poseidon2(TAG_PC, ownerPK, rho, rcm)`.
    /// Returns `true` iff this anonymous ticket's payout belongs to `ownerPK`.
    static func matchesPayoutNote(
        payoutPC: Data,
        payoutCiphertext: Data,
        ek: Curve25519.KeyAgreement.PrivateKey,
        ownerPK: EarthFr
    ) -> Bool {
        guard payoutPC.count == 32, payoutCiphertext.count == v2CiphertextBytes else { return false }
        let c = Data(payoutCiphertext)
        let epk = c.prefix(32)
        guard let key = try? deriveKey(esk: ek, peer: epk, salt: v2Salt, info: epk),
              let pt = try? openBox(c.suffix(from: 32), key: key),
              pt.count == v2PlaintextBytes else {
            return false
        }
        let p = [UInt8](pt)
        guard p[0] == v2BlindVersion,
              let rho = try? EarthFr(bytes: Data(p[1 ..< 33])),
              let rcm = try? EarthFr(bytes: Data(p[33 ..< 65])) else {
            return false
        }
        return EarthPrivacyHash.pc(ownerPK: ownerPK, rho: rho, rcm: rcm).bytes == payoutPC
    }

    /// Trial-decrypts a v2 value-blind (177-byte) ciphertext using `ek` and verifies `cm` against `(denom, value)`.
    static func tryDecryptBlindV2(
        _ ct: Data,
        cm: EarthFr,
        denom: String,
        value: UInt64,
        ek: Curve25519.KeyAgreement.PrivateKey,
        ownerPK: EarthFr
    ) -> EarthOpenedNote? {
        guard ct.count == v2CiphertextBytes else { return nil }
        let c = Data(ct)
        let epk = c.prefix(32)
        guard let key = try? deriveKey(esk: ek, peer: epk, salt: v2Salt, info: epk),
              let pt = try? openBox(c.suffix(from: 32), key: key),
              pt.count == v2PlaintextBytes
        else { return nil }

        let p = [UInt8](pt)
        guard p[0] == v2BlindVersion else { return nil }
        guard let rho = try? EarthFr(bytes: Data(p[1 ..< 33])),
              let rcm = try? EarthFr(bytes: Data(p[33 ..< 65]))
        else { return nil }

        let asset = EarthPrivacyHash.assetID(denom)
        let pc = EarthPrivacyHash.pc(ownerPK: ownerPK, rho: rho, rcm: rcm)
        guard EarthPrivacyHash.cm(asset: asset, value: value, pc: pc) == cm else { return nil }

        let memo = trimMemo(Array(p[65 ..< 129]))
        return EarthOpenedNote(denom: denom, value: value, rho: rho, rcm: rcm, memo: memo)
    }

    /// Verifies an open mint row (0-byte ciphertext, public `(owner_pk, rho, rcm, amount)`).
    static func tryOpenMint(
        cm: EarthFr,
        denom: String,
        value: UInt64,
        rowOwnerPK: EarthFr,
        rho: EarthFr,
        rcm: EarthFr,
        myOwnerPK: EarthFr
    ) -> EarthOpenedNote? {
        guard rowOwnerPK == myOwnerPK else { return nil }
        let asset = EarthPrivacyHash.assetID(denom)
        let pc = EarthPrivacyHash.pc(ownerPK: myOwnerPK, rho: rho, rcm: rcm)
        guard EarthPrivacyHash.cm(asset: asset, value: value, pc: pc) == cm else { return nil }
        return EarthOpenedNote(denom: denom, value: value, rho: rho, rcm: rcm, memo: Data())
    }

    // MARK: - Internals

    private static func deriveKey(
        esk: Curve25519.KeyAgreement.PrivateKey,
        peer: Data,
        salt: Data,
        info: Data
    ) throws -> SymmetricKey {
        guard let pub = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: peer) else {
            throw Error.badKey
        }
        let shared: SharedSecret
        do {
            shared = try esk.sharedSecretFromKeyAgreement(with: pub)
        } catch {
            throw Error.lowOrderPoint
        }
        let raw = shared.withUnsafeBytes { Data($0) }
        guard raw.contains(where: { $0 != 0 }) else { throw Error.lowOrderPoint }
        return HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: raw),
            salt: salt,
            info: info,
            outputByteCount: 32
        )
    }

    private static func openBox(_ body: Data, key: SymmetricKey) throws -> Data {
        let b = Data(body)
        guard b.count >= 16 else { throw Error.badKey }
        let box = try ChaChaPoly.SealedBox(
            nonce: zeroNonce,
            ciphertext: b.prefix(b.count - 16),
            tag: b.suffix(16)
        )
        return try ChaChaPoly.open(box, using: key, authenticating: Data())
    }

    private static func trimMemo(_ memo: [UInt8]) -> Data {
        let end = (memo.lastIndex { $0 != 0 }).map { $0 + 1 } ?? 0
        return Data(memo[0 ..< end])
    }
}
