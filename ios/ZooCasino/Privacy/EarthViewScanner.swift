import CryptoKit
import Foundation
import Security

/// App-private iOS Keychain storage for the user's read-only Full Viewing Key (`erthfvk1...`).
/// Uses the app's own default Keychain container — no shared access group required.
enum EarthViewKeychain {
    private static let service = "network.erth.ZooCasino.fvk"
    private static let account = "earth-3"

    static func save(fvk: String) {
        let data = Data(fvk.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let str = String(data: data, encoding: .utf8),
              !str.isEmpty else {
            return nil
        }
        return str
    }

    static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// Lightweight, pure-Swift EarthView Full Viewing Key (`erthfvk1...`) balance scanner.
///
/// Syncs incrementally from the Earth Network `earth-3` privacy indexer:
///   1. `GET /privacy/status` -> validates `chain_id == "earth-3"` and `/privacy/earth-3/<genesis>`
///   2. Pages `/notes?from_pos=<aligned>&limit=1000` (format 3) -> trial-decrypts v1 (217B),
///      v2 blind (177B), and open mints (0B) with `ek` & `owner_pk`
///   3. Pages `/nullifiers?from_height=<cursor>&limit=1000` -> marks spent notes via
///      `nf = Poseidon2(TAG_NF, nk, rho, position)`
///   4. Persists cursors + discovered notes locally for instant incremental refreshes with
///      zero app switching to Earth Wallet and zero spend authority.
actor EarthViewScanner {
    static let chainID = "earth-3"
    static let noteFormat = 3
    static let pageSize = 1000
    private static let maxBusyRetries = 3

    struct ScanResult: Equatable, Sendable {
        let shieldedAnmlUanml: UInt64
        let shieldedErthUerth: UInt64
        let syncedHeight: UInt64
        let unspentNoteCount: Int
    }

    enum ScanError: Swift.Error, LocalizedError {
        case invalidURL
        case indexerHalted(String)
        case wrongChain(String)
        case badBase(String)
        case unsupportedFormat(Int)
        case missingField(String)
        case httpError(Int)
        case baseMoved

        var errorDescription: String? {
            switch self {
            case .invalidURL: "Invalid privacy indexer URL."
            case let .indexerHalted(r): "Privacy indexer halted: \(r)"
            case let .wrongChain(c): "Privacy indexer serves \(c), expected \(EarthViewScanner.chainID)."
            case let .badBase(b): "Unexpected indexer base path: \(b)"
            case let .unsupportedFormat(f): "Unsupported note stream format \(f)."
            case let .missingField(f): "Indexer notes response missing column '\(f)'."
            case let .httpError(c): "Privacy indexer HTTP \(c)."
            case .baseMoved: "Privacy indexer chain base moved."
            }
        }
    }

    private struct ScannedNote: Codable, Equatable {
        let position: UInt64
        let height: UInt64
        let denom: String
        let value: UInt64
        let nfHex: String
        var spentHeight: UInt64?

        var isUnspent: Bool { spentHeight == nil }
    }

    private struct CacheState: Codable {
        var chainID: String
        var genesis: String
        var fvkFingerprint: String
        var notesNext: UInt64
        var notesHeight: UInt64
        var nullifiersNext: UInt64
        var notes: [ScannedNote]
    }

    private let session: URLSession
    private var cache: CacheState?

    init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 60
        cfg.httpAdditionalHeaders = ["Accept-Encoding": "gzip"]
        self.session = URLSession(configuration: cfg)
        self.cache = Self.loadCacheFromDisk()
    }

    /// Incrementally syncs notes & nullifiers for `fvk` against `indexerBaseURL`.
    func sync(fvk: EarthFullViewingKey, indexerBaseURL: String) async throws -> ScanResult {
        guard let host = URL(string: indexerBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              host.scheme == "https" || host.scheme == "http" else {
            throw ScanError.invalidURL
        }
        do {
            return try await syncOnce(fvk: fvk, host: host)
        } catch ScanError.baseMoved {
            return try await syncOnce(fvk: fvk, host: host)
        }
    }

    /// Wipes all cached cursors and discovered notes from memory and disk.
    func clearCache() {
        cache = nil
        try? FileManager.default.removeItem(at: Self.cacheFileURL())
    }

    // MARK: - Incremental Sync Pipeline

    private func syncOnce(fvk: EarthFullViewingKey, host: URL) async throws -> ScanResult {
        // 1. Fetch /privacy/status and validate chain_id + base path.
        let statusJSON = try await fetchJSON(host: host, path: "/privacy/status")
        if let halted = statusJSON["halted"] as? String, !halted.isEmpty {
            throw ScanError.indexerHalted(halted)
        }
        let reportedChain = (statusJSON["chain_id"] as? String) ?? ""
        guard reportedChain == Self.chainID else {
            throw ScanError.wrongChain(reportedChain.isEmpty ? "unknown" : reportedChain)
        }
        let genesis = (statusJSON["genesis"] as? String) ?? ""
        let base = (statusJSON["base"] as? String) ?? ""
        guard Self.isValidBase(base, chainID: reportedChain, genesis: genesis) else {
            throw ScanError.badBase(base)
        }

        let fp = fvk.fingerprint
        var state: CacheState
        if let existing = cache,
           existing.chainID == Self.chainID,
           existing.genesis == genesis,
           existing.fvkFingerprint == fp {
            state = existing
        } else {
            state = CacheState(
                chainID: Self.chainID,
                genesis: genesis,
                fvkFingerprint: fp,
                notesNext: 0,
                notesHeight: 0,
                nullifiersNext: 0,
                notes: []
            )
        }

        let ekPriv = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: fvk.ek)
        var denoms = EarthAssetDenoms(state.notes.map(\.denom))
        var seenPositions = Set(state.notes.map(\.position))

        // 2. Sync notes stream incrementally from aligned page boundary.
        while true {
            try Task.checkCancellation()
            let from = state.notesNext - (state.notesNext % UInt64(Self.pageSize))
            let pageJSON = try await fetchJSON(host: host, path: "\(base)/notes?from_pos=\(from)&limit=\(Self.pageSize)")

            let format = Self.asInt(pageJSON["format"]) ?? 1
            guard format == Self.noteFormat else {
                throw ScanError.unsupportedFormat(format)
            }
            guard let fields = pageJSON["fields"] as? [String] else {
                throw ScanError.missingField("fields")
            }
            let required = ["position", "height", "cm", "ciphertext", "amount", "owner_pk", "rho", "rcm"]
            var col: [String: Int] = [:]
            for name in required {
                guard let idx = fields.firstIndex(of: name) else {
                    throw ScanError.missingField(name)
                }
                col[name] = idx
            }

            let rows = (pageJSON["notes"] as? [[Any]]) ?? []
            let syncedHeight = Self.asUInt64(pageJSON["synced_height"]) ?? state.notesHeight
            let complete = (pageJSON["complete"] as? Bool) ?? false

            let posIdx = col["position"]!
            let heightIdx = col["height"]!
            let cmIdx = col["cm"]!
            let ctIdx = col["ciphertext"]!
            let amtIdx = col["amount"]!
            let opkIdx = col["owner_pk"]!
            let rhoIdx = col["rho"]!
            let rcmIdx = col["rcm"]!

            for row in rows {
                guard row.count > max(posIdx, heightIdx, cmIdx, ctIdx, amtIdx, opkIdx, rhoIdx, rcmIdx),
                      let pos = Self.asUInt64(row[posIdx]),
                      pos >= state.notesNext else {
                    continue
                }
                guard let height = Self.asUInt64(row[heightIdx]),
                      let cmHex = row[cmIdx] as? String,
                      let cm = try? EarthFr(hex: cmHex) else {
                    continue
                }

                let ctB64 = row[ctIdx] as? String
                let amountStr = row[amtIdx] as? String
                var opened: EarthOpenedNote?

                if let ctB64, !ctB64.isEmpty {
                    guard let ctData = Data(base64Encoded: ctB64) else { continue }
                    if ctData.count == EarthNoteCipher.v1CiphertextBytes {
                        opened = EarthNoteCipher.tryDecryptV1(
                            ctData,
                            cm: cm,
                            ek: ekPriv,
                            ownerPK: fvk.ownerPK,
                            denoms: denoms
                        )
                    } else if ctData.count == EarthNoteCipher.v2CiphertextBytes,
                              let amt = Self.parsePublicAmount(amountStr) {
                        opened = EarthNoteCipher.tryDecryptBlindV2(
                            ctData,
                            cm: cm,
                            denom: amt.denom,
                            value: amt.value,
                            ek: ekPriv,
                            ownerPK: fvk.ownerPK
                        )
                    }
                } else {
                    // Open mint (referral / protocol open mint)
                    if let amt = Self.parsePublicAmount(amountStr),
                       let opkHex = row[opkIdx] as? String,
                       let rhoHex = row[rhoIdx] as? String,
                       let rcmHex = row[rcmIdx] as? String,
                       let rowOPK = try? EarthFr(hex: opkHex),
                       let rho = try? EarthFr(hex: rhoHex),
                       let rcm = try? EarthFr(hex: rcmHex) {
                        opened = EarthNoteCipher.tryOpenMint(
                            cm: cm,
                            denom: amt.denom,
                            value: amt.value,
                            rowOwnerPK: rowOPK,
                            rho: rho,
                            rcm: rcm,
                            myOwnerPK: fvk.ownerPK
                        )
                    }
                }

                if let note = opened, note.value > 0, note.value <= UInt64(Int64.max), pos <= 0xffff_ffff {
                    denoms.learn(note.denom)
                    if seenPositions.insert(pos).inserted {
                        let nf = EarthPrivacyHash.nf(nk: fvk.nk, rho: note.rho, position: pos)
                        state.notes.append(ScannedNote(
                            position: pos,
                            height: height,
                            denom: note.denom,
                            value: note.value,
                            nfHex: nf.hex,
                            spentHeight: nil
                        ))
                    }
                }
            }

            let advanced = from &+ UInt64(rows.count)
            if advanced > state.notesNext {
                state.notesNext = advanced
            }
            state.notesHeight = max(state.notesHeight, syncedHeight)

            if !complete || rows.isEmpty {
                break
            }
        }

        // 3. Sync nullifiers up to notesHeight so spent notes are deducted accurately.
        var unspentByNF: [String: Int] = [:]
        for (i, n) in state.notes.enumerated() where n.isUnspent {
            unspentByNF[n.nfHex] = i
        }
        let ceiling = state.notesHeight
        while state.nullifiersNext <= ceiling {
            try Task.checkCancellation()
            let pageJSON = try await fetchJSON(
                host: host,
                path: "\(base)/nullifiers?from_height=\(state.nullifiersNext)&limit=\(Self.pageSize)"
            )
            let blocks = (pageJSON["blocks"] as? [[Any]]) ?? []
            let nextHeight = Self.asUInt64(pageJSON["next_height"]) ?? state.nullifiersNext
            let complete = (pageJSON["complete"] as? Bool) ?? false

            for block in blocks {
                guard block.count >= 2,
                      let h = Self.asUInt64(block[0]),
                      let nfs = block[1] as? [String] else { continue }
                if h > ceiling { break }
                for nf in nfs {
                    let lower = nf.lowercased()
                    if let idx = unspentByNF.removeValue(forKey: lower) {
                        state.notes[idx].spentHeight = h
                    }
                }
            }

            let clampedNext = min(nextHeight, ceiling &+ 1)
            if clampedNext <= state.nullifiersNext {
                if !complete { break }
                state.nullifiersNext &+= 1
            } else {
                state.nullifiersNext = clampedNext
            }
            if !complete {
                break
            }
        }

        // 4. Persist state & aggregate live unspent shielded balances.
        cache = state
        Self.saveCacheToDisk(state)

        var anml: UInt64 = 0
        var erth: UInt64 = 0
        var unspentCount = 0
        for note in state.notes where note.isUnspent {
            unspentCount += 1
            if note.denom == "uanml" {
                anml = anml.addingReportingOverflow(note.value).overflow ? UInt64.max : anml + note.value
            } else if note.denom == "uerth" {
                erth = erth.addingReportingOverflow(note.value).overflow ? UInt64.max : erth + note.value
            }
        }
        return ScanResult(
            shieldedAnmlUanml: anml,
            shieldedErthUerth: erth,
            syncedHeight: state.notesHeight,
            unspentNoteCount: unspentCount
        )
    }

    // MARK: - HTTP & Parsing Helpers

    private func fetchJSON(host: URL, path: String) async throws -> [String: Any] {
        let baseStr = host.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard path.hasPrefix("/"), !path.hasPrefix("//"),
              let url = URL(string: baseStr + path),
              url.scheme == host.scheme, url.host == host.host, url.port == host.port else {
            throw ScanError.invalidURL
        }

        var attempt = 0
        while true {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse else { throw ScanError.httpError(0) }
            if http.statusCode == 404 {
                throw ScanError.baseMoved
            }
            if (http.statusCode == 503 || http.statusCode == 429) && attempt < Self.maxBusyRetries {
                attempt += 1
                let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(UInt64.init) ?? UInt64(1 << (attempt - 1))
                let waitSec = min(max(1, retryAfter), 10)
                try await Task.sleep(for: .seconds(waitSec))
                continue
            }
            guard (200 ... 299).contains(http.statusCode) else {
                throw ScanError.httpError(http.statusCode)
            }
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw ScanError.httpError(http.statusCode)
            }
            return obj
        }
    }

    private static func isValidBase(_ base: String, chainID: String, genesis: String) -> Bool {
        guard genesis.count == 16,
              genesis.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) }) else {
            return false
        }
        return base == "/privacy/\(chainID)/\(genesis)"
    }

    private static func parsePublicAmount(_ raw: String?) -> (value: UInt64, denom: String)? {
        guard let raw, !raw.isEmpty else { return nil }
        let digits = raw.prefix { $0.isASCII && $0.isNumber }
        let denom = String(raw.dropFirst(digits.count))
        guard !digits.isEmpty,
              EarthAssetDenoms.isValidDenom(denom),
              let v = UInt64(digits),
              v <= UInt64(Int64.max) else {
            return nil
        }
        return (v, denom)
    }

    private static func asUInt64(_ val: Any?) -> UInt64? {
        if let u = val as? UInt64 { return u }
        if let i = val as? Int, i >= 0 { return UInt64(i) }
        if let n = val as? NSNumber {
            let v = n.int64Value
            return v >= 0 ? UInt64(v) : nil
        }
        if let s = val as? String { return UInt64(s) }
        return nil
    }

    private static func asInt(_ val: Any?) -> Int? {
        if let i = val as? Int { return i }
        if let n = val as? NSNumber { return n.intValue }
        if let s = val as? String { return Int(s) }
        return nil
    }

    // MARK: - Disk Persistence

    private static func cacheFileURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("earthview_fvk_cache_v1.json")
    }

    private static func loadCacheFromDisk() -> CacheState? {
        let url = cacheFileURL()
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CacheState.self, from: data)
    }

    private static func saveCacheToDisk(_ state: CacheState) {
        let url = cacheFileURL()
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
