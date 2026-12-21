import Foundation
import Security

/// BN254 scalar field element in Montgomery form (four little-endian 64-bit limbs).
///
/// Pure-Swift, zero external dependencies. Bit-for-bit identical to
/// `EarthCore/Privacy/Fr.swift` and `earth-network-chain/zk/privacy` (`gnark-crypto`).
struct EarthFr: Hashable, Sendable, Codable, CustomStringConvertible {
    typealias Limbs = (UInt64, UInt64, UInt64, UInt64)

    var m0: UInt64
    var m1: UInt64
    var m2: UInt64
    var m3: UInt64

    var limbs: Limbs { (m0, m1, m2, m3) }

    init(mont l: Limbs) {
        (m0, m1, m2, m3) = l
    }

    enum Error: Swift.Error, Equatable {
        case notCanonical
        case badLength(Int)
        case badHex(String)
        case badDecimal(String)
        case tooShortForReduction
    }

    // MARK: - BN254 Fr Constants

    /// Field modulus p = 21888242871839275222246405745257275088548364400416034343698204186575808495617.
    static let p: Limbs = (
        0x43e1_f593_f000_0001,
        0x2833_e848_79b9_7091,
        0xb850_45b6_8181_585d,
        0x3064_4e72_e131_a029
    )

    /// -p^-1 mod 2^64.
    static let inv: UInt64 = 0xc2e1_f593_efff_ffff

    /// 2^512 mod p, for converting canonical limbs into Montgomery form.
    static let r2: Limbs = (
        0x1bb8_e645_ae21_6da7,
        0x53fe_3ab1_e35c_59e3,
        0x8c49_833d_53bb_8085,
        0x0216_d0b1_7f4e_44a5
    )

    /// 2^64 mod p (canonical limbs = (0, 1, 0, 0)), lifted into Montgomery form.
    static let two64: EarthFr = EarthFr(mont: mont((0, 1, 0, 0), r2))

    static let zero = EarthFr(mont: (0, 0, 0, 0))
    static let one = EarthFr(UInt64(1))

    // MARK: - Construction

    init(_ v: UInt64) {
        self.init(mont: Self.mont((v, 0, 0, 0), Self.r2))
    }

    /// Parses exactly 32 big-endian bytes of a canonical field element (< p).
    init(bytes: Data) throws {
        guard bytes.count == 32 else { throw Error.badLength(bytes.count) }
        let b = [UInt8](bytes)
        func word(_ start: Int) -> UInt64 {
            var w: UInt64 = 0
            for i in 0 ..< 8 {
                w = (w << 8) | UInt64(b[start + i])
            }
            return w
        }
        let w3 = word(0)
        let w2 = word(8)
        let w1 = word(16)
        let w0 = word(24)
        let l: Limbs = (w0, w1, w2, w3)
        guard !Self.geP(l) else { throw Error.notCanonical }
        self.init(mont: Self.mont(l, Self.r2))
    }

    /// Parses canonical hex (optional `0x` prefix, up to 64 hex chars, value < p).
    init(hex: String) throws {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        let s = trimmed.hasPrefix("0x") || trimmed.hasPrefix("0X") ? String(trimmed.dropFirst(2)) : trimmed
        guard !s.isEmpty else { throw Error.badHex(hex) }
        guard let raw = Self.hexToBytes(s) else { throw Error.badHex(hex) }
        // Strip leading zero bytes beyond 32 bytes only if they are actually zero; reject oversized values.
        let trimmedBytes: [UInt8]
        if raw.count > 32 {
            let extra = raw.prefix(raw.count - 32)
            guard extra.allSatisfy({ $0 == 0 }) else { throw Error.notCanonical }
            trimmedBytes = Array(raw.suffix(32))
        } else {
            trimmedBytes = [UInt8](repeating: 0, count: 32 - raw.count) + raw
        }
        try self.init(bytes: Data(trimmedBytes))
    }

    /// Parses a non-negative decimal integer mod p (used for Poseidon2 constants).
    init(decimal: String) throws {
        guard !decimal.isEmpty else { throw Error.badDecimal(decimal) }
        let ten = EarthFr(UInt64(10))
        var acc = EarthFr.zero
        for b in decimal.utf8 {
            guard b >= 0x30 && b <= 0x39 else { throw Error.badDecimal(decimal) }
            acc = acc * ten + EarthFr(UInt64(b - 0x30))
        }
        self = acc
    }

    /// Reduces an arbitrary big-endian byte buffer (at least 48 bytes) mod p.
    static func fromWideBytes(_ b: Data) throws -> EarthFr {
        guard b.count >= 48 else { throw Error.tooShortForReduction }
        return fromBigEndianModP(b)
    }

    /// Reduces an arbitrary-length big-endian byte sequence mod p.
    static func fromBigEndianModP(_ b: Data) -> EarthFr {
        let base = EarthFr(UInt64(256))
        var acc = EarthFr.zero
        for byte in b {
            acc = acc * base + EarthFr(UInt64(byte))
        }
        return acc
    }

    /// Cryptographically uniform random field element using 64 bytes from `SecRandomCopyBytes`.
    static func randomField() -> EarthFr {
        var buf = Data(count: 64)
        let status = buf.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 64, $0.baseAddress!) }
        precondition(status == errSecSuccess, "SecRandomCopyBytes failed")
        return fromBigEndianModP(buf)
    }

    // MARK: - Serialization

    var canonical: Limbs { Self.mont(limbs, (1, 0, 0, 0)) }

    /// 32 bytes big-endian canonical representation.
    var bytes: Data {
        let c = canonical
        var out = Data(count: 32)
        for (k, w) in [c.3, c.2, c.1, c.0].enumerated() {
            for i in 0 ..< 8 {
                out[8 * k + i] = UInt8(truncatingIfNeeded: w >> UInt64(56 - 8 * i))
            }
        }
        return out
    }

    var hex: String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    var isZero: Bool { (m0 | m1 | m2 | m3) == 0 }

    var description: String { hex }

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        try self.init(hex: s)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(hex)
    }

    static func == (a: EarthFr, b: EarthFr) -> Bool {
        a.m0 == b.m0 && a.m1 == b.m1 && a.m2 == b.m2 && a.m3 == b.m3
    }

    func hash(into h: inout Hasher) {
        h.combine(m0); h.combine(m1); h.combine(m2); h.combine(m3)
    }

    // MARK: - Field Arithmetic

    static func + (a: EarthFr, b: EarthFr) -> EarthFr { EarthFr(mont: add(a.limbs, b.limbs)) }
    static func - (a: EarthFr, b: EarthFr) -> EarthFr { EarthFr(mont: sub(a.limbs, b.limbs)) }
    static func * (a: EarthFr, b: EarthFr) -> EarthFr { EarthFr(mont: mont(a.limbs, b.limbs)) }
    func square() -> EarthFr { EarthFr(mont: Self.mont(limbs, limbs)) }

    @inline(__always)
    private static func mac(_ a: UInt64, _ b: UInt64, _ c: UInt64, _ carry: UInt64) -> (UInt64, UInt64) {
        let (hi, lo) = a.multipliedFullWidth(by: b)
        let (l1, o1) = lo.addingReportingOverflow(c)
        let (l2, o2) = l1.addingReportingOverflow(carry)
        return (hi &+ (o1 ? 1 : 0) &+ (o2 ? 1 : 0), l2)
    }

    @inline(__always)
    private static func adc(_ x: UInt64, _ y: UInt64) -> (UInt64, UInt64) {
        let (s, o) = x.addingReportingOverflow(y)
        return (s, o ? 1 : 0)
    }

    @inline(__always)
    private static func geP(_ t: Limbs) -> Bool {
        if t.3 != p.3 { return t.3 > p.3 }
        if t.2 != p.2 { return t.2 > p.2 }
        if t.1 != p.1 { return t.1 > p.1 }
        return t.0 >= p.0
    }

    @inline(__always)
    private static func subP(_ t: Limbs) -> Limbs {
        let (r0, b0) = t.0.subtractingReportingOverflow(p.0)
        let (x1, c1) = t.1.subtractingReportingOverflow(p.1)
        let (r1, d1) = x1.subtractingReportingOverflow(b0 ? 1 : 0)
        let (x2, c2) = t.2.subtractingReportingOverflow(p.2)
        let (r2, d2) = x2.subtractingReportingOverflow((c1 || d1) ? 1 : 0)
        let (x3, _) = t.3.subtractingReportingOverflow(p.3)
        let r3 = x3 &- ((c2 || d2) ? 1 : 0)
        return (r0, r1, r2, r3)
    }

    @inline(__always)
    private static func reduceOnce(_ t: Limbs, _ top: UInt64) -> Limbs {
        (top != 0 || geP(t)) ? subP(t) : t
    }

    @inline(__always)
    private static func add(_ a: Limbs, _ b: Limbs) -> Limbs {
        let (s0, c0) = adc(a.0, b.0)
        let (x1, c1) = adc(a.1, b.1); let (s1, d1) = adc(x1, c0)
        let (x2, c2) = adc(a.2, b.2); let (s2, d2) = adc(x2, c1 | d1)
        let s3 = a.3 &+ b.3 &+ (c2 | d2)
        return reduceOnce((s0, s1, s2, s3), 0)
    }

    @inline(__always)
    private static func sub(_ a: Limbs, _ b: Limbs) -> Limbs {
        let (r0, b0) = a.0.subtractingReportingOverflow(b.0)
        let (x1, c1) = a.1.subtractingReportingOverflow(b.1)
        let (r1, d1) = x1.subtractingReportingOverflow(b0 ? 1 : 0)
        let (x2, c2) = a.2.subtractingReportingOverflow(b.2)
        let (r2, d2) = x2.subtractingReportingOverflow((c1 || d1) ? 1 : 0)
        let (x3, c3) = a.3.subtractingReportingOverflow(b.3)
        let (r3, d3) = x3.subtractingReportingOverflow((c2 || d2) ? 1 : 0)
        guard c3 || d3 else { return (r0, r1, r2, r3) }
        let (s0, e0) = adc(r0, p.0)
        let (y1, e1) = adc(r1, p.1); let (s1, f1) = adc(y1, e0)
        let (y2, e2) = adc(r2, p.2); let (s2, f2) = adc(y2, e1 | f1)
        let s3 = r3 &+ p.3 &+ (e2 | f2)
        return (s0, s1, s2, s3)
    }

    /// Montgomery product a * b * 2^-256 mod p (CIOS), unrolled.
    @inline(__always)
    static func mont(_ a: Limbs, _ b: Limbs) -> Limbs {
        var t0: UInt64 = 0, t1: UInt64 = 0, t2: UInt64 = 0, t3: UInt64 = 0, t4: UInt64 = 0, t5: UInt64 = 0
        var c: UInt64 = 0
        var m: UInt64 = 0
        _ = t5
        // word 0
        c = 0
        (c, t0) = mac(a.0, b.0, t0, c)
        (c, t1) = mac(a.1, b.0, t1, c)
        (c, t2) = mac(a.2, b.0, t2, c)
        (c, t3) = mac(a.3, b.0, t3, c)
        (t4, t5) = adc(t4, c)
        m = t0 &* inv
        (c, _) = mac(m, p.0, t0, 0)
        (c, t0) = mac(m, p.1, t1, c)
        (c, t1) = mac(m, p.2, t2, c)
        (c, t2) = mac(m, p.3, t3, c)
        (t3, c) = adc(t4, c)
        t4 = t5 &+ c
        // word 1
        c = 0
        (c, t0) = mac(a.0, b.1, t0, c)
        (c, t1) = mac(a.1, b.1, t1, c)
        (c, t2) = mac(a.2, b.1, t2, c)
        (c, t3) = mac(a.3, b.1, t3, c)
        (t4, t5) = adc(t4, c)
        m = t0 &* inv
        (c, _) = mac(m, p.0, t0, 0)
        (c, t0) = mac(m, p.1, t1, c)
        (c, t1) = mac(m, p.2, t2, c)
        (c, t2) = mac(m, p.3, t3, c)
        (t3, c) = adc(t4, c)
        t4 = t5 &+ c
        // word 2
        c = 0
        (c, t0) = mac(a.0, b.2, t0, c)
        (c, t1) = mac(a.1, b.2, t1, c)
        (c, t2) = mac(a.2, b.2, t2, c)
        (c, t3) = mac(a.3, b.2, t3, c)
        (t4, t5) = adc(t4, c)
        m = t0 &* inv
        (c, _) = mac(m, p.0, t0, 0)
        (c, t0) = mac(m, p.1, t1, c)
        (c, t1) = mac(m, p.2, t2, c)
        (c, t2) = mac(m, p.3, t3, c)
        (t3, c) = adc(t4, c)
        t4 = t5 &+ c
        // word 3
        c = 0
        (c, t0) = mac(a.0, b.3, t0, c)
        (c, t1) = mac(a.1, b.3, t1, c)
        (c, t2) = mac(a.2, b.3, t2, c)
        (c, t3) = mac(a.3, b.3, t3, c)
        (t4, t5) = adc(t4, c)
        m = t0 &* inv
        (c, _) = mac(m, p.0, t0, 0)
        (c, t0) = mac(m, p.1, t1, c)
        (c, t1) = mac(m, p.2, t2, c)
        (c, t2) = mac(m, p.3, t3, c)
        (t3, c) = adc(t4, c)
        t4 = t5 &+ c
        return reduceOnce((t0, t1, t2, t3), t4)
    }

    private static func hexToBytes(_ hex: String) -> [UInt8]? {
        let padded = hex.count.isMultiple(of: 2) ? hex : "0" + hex
        var out: [UInt8] = []
        out.reserveCapacity(padded.count / 2)
        let chars = Array(padded.utf8)
        func nibble(_ c: UInt8) -> UInt8? {
            switch c {
            case 0x30 ... 0x39: return c - 0x30
            case 0x41 ... 0x46: return c - 0x41 + 10
            case 0x61 ... 0x66: return c - 0x61 + 10
            default: return nil
            }
        }
        var i = 0
        while i < chars.count {
            guard let hi = nibble(chars[i]), let lo = nibble(chars[i + 1]) else { return nil }
            out.append((hi << 4) | lo)
            i += 2
        }
        return out
    }
}
