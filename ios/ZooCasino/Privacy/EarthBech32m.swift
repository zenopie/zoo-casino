import CryptoKit
import Foundation

/// BIP-350 Bech32m codec (lowercase, without BIP-173's 90-char cap),
/// matching `EarthCore/Privacy/ShieldedAddress.swift`.
enum EarthBech32m {
    enum Error: Swift.Error, Equatable {
        case mixedCase
        case malformed(String)
        case badChecksum
        case wrongHRP
        case badLength
        case unknownVersion
        case invalidKey
    }

    private static let charset = Array("qpzry9x8gf2tvdw0s3jn54khce6mua7l")
    private static let const: UInt32 = 0x2bc8_30a3
    private static let gen: [UInt32] = [0x3b6a_57b2, 0x2650_8e6d, 0x1ea1_19fa, 0x3d42_33dd, 0x2a14_62b3]

    private static func polymod(_ values: [UInt8]) -> UInt32 {
        var chk: UInt32 = 1
        for v in values {
            let top = chk >> 25
            chk = (chk & 0x01ff_ffff) << 5 ^ UInt32(v)
            for i in 0 ..< 5 where (top >> UInt32(i)) & 1 == 1 {
                chk ^= gen[i]
            }
        }
        return chk
    }

    private static func hrpExpand(_ hrp: String) -> [UInt8] {
        let b = Array(hrp.utf8)
        return b.map { $0 >> 5 } + [0] + b.map { $0 & 31 }
    }

    static func encode(hrp: String, data: [UInt8]) -> String {
        let mod = polymod(hrpExpand(hrp) + data + [0, 0, 0, 0, 0, 0]) ^ const
        var s = hrp + "1"
        for d in data { s.append(charset[Int(d)]) }
        for i in 0 ..< 6 { s.append(charset[Int((mod >> UInt32(5 * (5 - i))) & 31)]) }
        return s
    }

    static func decode(_ s: String) throws -> (hrp: String, data: [UInt8]) {
        guard s == s.lowercased() || s == s.uppercased() else { throw Error.mixedCase }
        let str = Array(s.lowercased())
        guard let pos = str.lastIndex(of: "1"), pos >= 1, pos + 7 <= str.count else {
            throw Error.malformed("missing separator")
        }
        let hrp = String(str[0 ..< pos])
        var d: [UInt8] = []
        d.reserveCapacity(str.count - pos - 1)
        for c in str[(pos + 1)...] {
            guard let i = charset.firstIndex(of: c) else { throw Error.malformed("bad char") }
            d.append(UInt8(i))
        }
        guard polymod(hrpExpand(hrp) + d) == const else { throw Error.badChecksum }
        return (hrp, Array(d.dropLast(6)))
    }

    static func convertBits(_ data: [UInt8], from: Int, to: Int, pad: Bool) throws -> [UInt8] {
        var acc = 0
        var bits = 0
        var out: [UInt8] = []
        let maxv = (1 << to) - 1
        for b in data {
            let v = Int(b)
            guard (v >> from) == 0 else { throw Error.malformed("invalid bit value") }
            acc = ((acc << from) | v) & 0xffff
            bits += from
            while bits >= to {
                bits -= to
                out.append(UInt8((acc >> bits) & maxv))
            }
        }
        if pad {
            if bits > 0 { out.append(UInt8((acc << (to - bits)) & maxv)) }
        } else {
            guard bits < from, ((acc << (to - bits)) & maxv) == 0 else {
                throw Error.malformed("invalid padding")
            }
        }
        return out
    }
}

/// Shielded Address (`erthz1...`): `0x01 || owner_pk(32) || ek_pub(32)` (65 bytes).
struct EarthShieldedAddress: Hashable, Sendable {
    static let hrp = "erthz"
    static let version: UInt8 = 1
    static let payloadBytes = 65

    let ownerPK: EarthFr
    let ekPub: Data

    init(ownerPK: EarthFr, ekPub: Data) throws {
        guard ekPub.count == 32 else { throw EarthBech32m.Error.badLength }
        self.ownerPK = ownerPK
        self.ekPub = Data(ekPub)
    }

    var payload: Data { Data([Self.version]) + ownerPK.bytes + ekPub }

    func encode() -> String {
        let bits = try! EarthBech32m.convertBits([UInt8](payload), from: 8, to: 5, pad: true)
        return EarthBech32m.encode(hrp: Self.hrp, data: bits)
    }

    static func decode(_ s: String) throws -> EarthShieldedAddress {
        let (hrp, data) = try EarthBech32m.decode(s.trimmingCharacters(in: .whitespacesAndNewlines))
        guard hrp == Self.hrp else { throw EarthBech32m.Error.wrongHRP }
        let payload = try EarthBech32m.convertBits(data, from: 5, to: 8, pad: false)
        guard payload.count == payloadBytes else { throw EarthBech32m.Error.badLength }
        guard payload[0] == version else { throw EarthBech32m.Error.unknownVersion }
        let ownerPK = try EarthFr(bytes: Data(payload[1 ..< 33]))
        return try EarthShieldedAddress(ownerPK: ownerPK, ekPub: Data(payload[33 ..< 65]))
    }
}

/// Orchard-grade Full Viewing Key (`erthfvk1...`):
/// Payload (161 bytes): `0x01 || ak_x(32) || ak_y(32) || nk(32) || ek(32) || ovk(32)`.
///
/// Grants full read-only visibility (incoming notes + spend detection via `nk`)
/// without ever holding spend authority (`ask`).
struct EarthFullViewingKey: Hashable, Sendable {
    static let hrp = "erthfvk"
    static let version: UInt8 = 1
    static let payloadBytes = 161

    private static let grumpkinB: EarthFr = EarthFr.zero - EarthFr(UInt64(17))

    let akX: EarthFr
    let akY: EarthFr
    let nk: EarthFr
    let ek: Data
    let ovk: Data
    let ownerPK: EarthFr
    let ekPub: Data

    init(akX: EarthFr, akY: EarthFr, nk: EarthFr, ek: Data, ovk: Data) throws {
        // Verify ak is a non-infinity point on Grumpkin: y^2 == x^3 - 17 over BN254 Fr.
        guard !(akX.isZero && akY.isZero) else { throw EarthBech32m.Error.invalidKey }
        guard akY.square() == akX.square() * akX + Self.grumpkinB else {
            throw EarthBech32m.Error.invalidKey
        }
        guard ek.count == 32, ovk.count == 32 else { throw EarthBech32m.Error.badLength }
        let priv = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: ek)
        self.akX = akX
        self.akY = akY
        self.nk = nk
        self.ek = Data(ek)
        self.ovk = Data(ovk)
        self.ownerPK = EarthPrivacyHash.ownerPK(akX: akX, akY: akY, nk: nk)
        self.ekPub = priv.publicKey.rawRepresentation
    }

    var shieldedAddress: String {
        (try? EarthShieldedAddress(ownerPK: ownerPK, ekPub: ekPub).encode()) ?? ""
    }

    /// Non-sensitive fingerprint (first 16 hex chars of SHA-256(ownerPK)) for local cache scoping.
    var fingerprint: String {
        let digest = SHA256.hash(data: ownerPK.bytes)
        return digest.prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    static func decode(_ s: String) throws -> EarthFullViewingKey {
        let (hrp, data) = try EarthBech32m.decode(s.trimmingCharacters(in: .whitespacesAndNewlines))
        guard hrp == Self.hrp else { throw EarthBech32m.Error.wrongHRP }
        let payload = try EarthBech32m.convertBits(data, from: 5, to: 8, pad: false)
        guard payload.count == payloadBytes else { throw EarthBech32m.Error.badLength }
        guard payload[0] == version else { throw EarthBech32m.Error.unknownVersion }
        let akX = try EarthFr(bytes: Data(payload[1 ..< 33]))
        let akY = try EarthFr(bytes: Data(payload[33 ..< 65]))
        let nk = try EarthFr(bytes: Data(payload[65 ..< 97]))
        let ek = Data(payload[97 ..< 129])
        let ovk = Data(payload[129 ..< 161])
        return try EarthFullViewingKey(akX: akX, akY: akY, nk: nk, ek: ek, ovk: ovk)
    }
}
