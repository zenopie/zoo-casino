import Foundation

private struct SmartEnvelope<D: Decodable>: Decodable {
    let data: D
}

/// Read-only Earth Network LCD client for Zoo Casino.
///
/// Reads live Pool 1 (ANML/ERTH) spot rate from `x/dex`, CosmWasm smart contract
/// queries for rounds/tickets/burns, and Caretaker `x/allocation` option status.
struct EarthLCDClient {
    let baseURL: URL
    let session: URLSession

    init(baseURLString: String) {
        self.baseURL = URL(string: baseURLString) ?? URL(string: "https://lcd.erth.network")!
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        self.session = URLSession(configuration: cfg)
    }

    /// Queries Pool 1 (`ANML/ERTH`) on Earth's built-in DEX and returns `1 ANML` priced in `uerth`.
    func fetchOneAnmlInUerth() async -> UInt64? {
        let url = baseURL.appendingPathComponent("earth/dex/v1/pool/1")
        guard let (data, resp) = try? await session.data(from: url),
              let http = resp as? HTTPURLResponse,
              (200 ... 299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pool = json["pool"] as? [String: Any],
              let resErth = (pool["reserve_erth"] as? [String: Any])?["amount"] as? String,
              let resTok = (pool["reserve_token"] as? [String: Any])?["amount"] as? String,
              let e = Double(resErth),
              let a = Double(resTok),
              e > 0, a > 0 else {
            return nil
        }
        // 1 ANML = 1_000_000 uanml -> spot uerth equivalent
        return max(1, UInt64((e / a) * 1_000_000.0))
    }

    /// Queries a CosmWasm smart query via `/cosmwasm/wasm/v1/contract/{addr}/smart/{b64u}`.
    func smartQuery<T: Decodable>(contract: String, queryObject: [String: Any], as type: T.Type) async throws -> T {
        let queryData = try JSONSerialization.data(withJSONObject: queryObject, options: [.sortedKeys])
        // earth-edge allows URL-safe base64 with unescaped `=` padding in `{b64u}`.
        let b64u = queryData.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
        let base = baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/cosmwasm/wasm/v1/contract/\(contract)/smart/\(b64u)") else {
            throw URLError(.badURL)
        }

        let (data, resp) = try await session.data(from: url)
        guard let http = resp as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(SmartEnvelope<T>.self, from: data).data
    }

    /// Reads the Caretaker stream option's live share (weight & real pending uerth including unsettled reward_index delta).
    func fetchCaretakerOptionShare(optionID: UInt64) async -> (voteSharePercent: Double, accumulatedUerth: UInt64)? {
        let allURL = baseURL.appendingPathComponent("earth/allocation/v1/options/STREAM_ID_CARETAKER")
        guard let (allData, _) = try? await session.data(from: allURL),
              let allJSON = try? JSONSerialization.jsonObject(with: allData) as? [String: Any],
              let options = allJSON["options"] as? [[String: Any]],
              let opt = options.first(where: { ($0["id"] as? String) == String(optionID) }),
              let allocStr = opt["amount_allocated"] as? String,
              let accStr = opt["accumulated"] as? String,
              let alloc = Double(allocStr) else {
            return nil
        }

        let totalWeight = (allJSON["total_weight"] as? String).flatMap(Double.init) ?? 0.0
        let share = totalWeight > 0 ? (alloc / totalWeight) * 100.0 : 0.0

        // x/allocation settles ADDRESS options lazily on claim:
        // pending = accumulated + floor(amount_allocated * (reward_index - last_reward_index) / 1e18)
        var pendingUerth: UInt64 = UInt64(accStr) ?? 0
        if let rewardIdxStr = allJSON["reward_index"] as? String,
           let lastIdxStr = opt["last_reward_index"] as? String,
           let rewardIdx = Decimal(string: rewardIdxStr),
           let lastIdx = Decimal(string: lastIdxStr),
           let allocDec = Decimal(string: allocStr),
           rewardIdx > lastIdx, allocDec > 0 {
            let delta = rewardIdx - lastIdx
            let precision = Decimal(sign: .plus, exponent: 18, significand: 1)
            let unsettled = (allocDec * delta) / precision
            var floored = Decimal()
            var copy = unsettled
            NSDecimalRound(&floored, &copy, 0, .down)
            let unsettledU64 = NSDecimalNumber(decimal: floored).uint64Value
            pendingUerth = pendingUerth &+ unsettledU64
        }

        return (share, pendingUerth)
    }

    /// Fetches the official 48-byte (96-hex) drand Quicknet BLS12-381 signature for `round`.
    func fetchDrandQuicknetSignature(round: UInt64) async throws -> String {
        let chainHash = "52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971"
        let endpoints = [
            "https://api.drand.sh/\(chainHash)/public/\(round)",
            "https://drand.cloudflare.com/\(chainHash)/public/\(round)",
        ]
        var lastErr: Error = URLError(.cannotFindHost)
        for urlStr in endpoints {
            guard let url = URL(string: urlStr) else { continue }
            do {
                let (data, resp) = try await session.data(from: url)
                guard let http = resp as? HTTPURLResponse, (200 ... 299).contains(http.statusCode) else {
                    lastErr = URLError(.badServerResponse)
                    continue
                }
                if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let sig = json["signature"] as? String,
                   sig.count == 96 {
                    return sig
                }
            } catch {
                lastErr = error
            }
        }
        throw lastErr
    }
}
