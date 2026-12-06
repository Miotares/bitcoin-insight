//
//  MempoolAPI.swift
//  BitcoinWidgets
//
//  Typed access to the public mempool.space endpoints the Dashboard, the detail
//  screens and the history charts read. Every endpoint is defined once here
//  (they used to be spelled out in ~15 views), and every response goes through
//  HTTPClient, so HTTP errors are reported instead of being decoded as JSON.
//
//  Wallet and Explore requests stay on WalletAPIService.fetchWithRetry: they
//  share a rate-limit budget and Blockstream fallback these global stats don't need.
//

import Foundation

nonisolated enum MempoolAPI {
    static let baseURL = URL(string: "https://mempool.space/api")!

    private static func url(_ path: String) -> URL {
        URL(string: baseURL.absoluteString + path)!
    }

    private static func get<T: Decodable>(_ path: String, as type: T.Type = T.self) async throws -> T {
        try await HTTPClient.decode(from: url(path), as: T.self)
    }

    // MARK: - Live stats

    /// Live BTC price per currency code. mempool serves 7 currencies and a
    /// non-currency `time` field, which is dropped here.
    static func prices() async throws -> [String: Double] {
        let raw: [String: Double] = try await get("/v1/prices")
        return raw.filter { $0.key.count == 3 && $0.value > 0 }
    }

    static func tipHeight() async throws -> Int {
        let data = try await HTTPClient.data(from: url("/blocks/tip/height"))
        guard let height = Int(String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)) else { throw HTTPError.invalidResponse }
        return height
    }

    /// Newest blocks first (enriched v1 list).
    static func recentBlocks() async throws -> [BlockSummary] { try await get("/v1/blocks") }

    static func block(hash: String) async throws -> BlockData { try await get("/v1/block/\(hash)") }

    static func mempool() async throws -> MempoolInfo { try await get("/mempool") }

    static func recommendedFees() async throws -> RecommendedFees { try await get("/v1/fees/recommended") }

    static func projectedBlocks() async throws -> [ProjectedBlock] { try await get("/v1/fees/mempool-blocks") }

    static func difficultyAdjustment() async throws -> DifficultyAdjustment { try await get("/v1/difficulty-adjustment") }

    static func lightningLatest() async throws -> LightningStats {
        nonisolated struct Response: Decodable { let latest: LightningStats }
        return try await get("/v1/lightning/statistics/latest", as: Response.self).latest
    }

    // MARK: - History

    /// Daily hashrate for `period` ("1m", "3m", "1y", …) plus current values.
    static func hashrate(period: String) async throws -> HashrateHistory {
        try await get("/v1/mining/hashrate/\(period)")
    }

    /// Mempool tx-count samples for `period` ("24h", "1w", "1m", "1y").
    static func mempoolStatistics(period: String) async throws -> [MempoolStatEntry] {
        try await get("/v1/statistics/\(period)")
    }

    /// Daily Lightning snapshots for `period` ("1m", "3m", "1y", "3y").
    static func lightningHistory(period: String) async throws -> [LightningHistoryEntry] {
        try await get("/v1/lightning/statistics/\(period)")
    }

    /// Difficulty at each retarget in `period`, as (date, difficulty). The API
    /// returns positional rows: [timestamp, height, difficulty, adjustment].
    static func difficultyHistory(period: String) async throws -> [(date: Date, value: Double)] {
        let rows: [[Double]] = try await get("/v1/mining/difficulty-adjustments/\(period)")
        return rows.compactMap { row in
            row.count >= 3 ? (date: Date(timeIntervalSince1970: row[0]), value: row[2]) : nil
        }
    }

    /// Full price history for `currency` (empty for currencies mempool doesn't serve).
    static func historicalPrice(currency: String) async throws -> [(date: Date, price: Double)] {
        nonisolated struct Response: Decodable { let prices: [[String: Double]] }
        let code = currency.uppercased()
        let decoded: Response = try await get("/v1/historical-price?currency=\(code)")
        return decoded.prices.compactMap { dict in
            guard let t = dict["time"], let p = dict[code], p > 0 else { return nil }
            return (date: Date(timeIntervalSince1970: t), price: p)
        }
    }
}
