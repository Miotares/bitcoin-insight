//
//  ExploreService.swift
//  BitcoinWidgets
//
//  Read-only REST lookups for the Explore tab, all against mempool.space's
//  no-auth API. Reuses WalletAPIService.fetchWithRetry (shared 429 back-off and
//  request budget) and the shared BlockData model. Every call here is
//  user-initiated (search / opening a detail), never polled.
//

import Foundation

enum ExploreServiceError: Error {
    case notFound
    case invalidRequest
}

struct ExploreService {

    private static let base = "https://mempool.space"

    /// GET through WalletAPIService's shared gate (429 back-off, request budget).
    private static func data(_ path: String) async throws -> Data {
        guard let url = URL(string: base + path) else { throw ExploreServiceError.invalidRequest }
        return try await WalletAPIService.fetchWithRetry(url: url).0
    }

    private static func decode<T: Decodable>(_ path: String) async throws -> T {
        try JSONDecoder().decode(T.self, from: await data(path))
    }

    /// Recent blocks for the live feed's initial seed (one request on first open).
    /// Returns ~15 enriched blocks, newest first.
    static func fetchRecentBlocks() async throws -> [RecentBlock] {
        try await decode("/api/v1/blocks")
    }

    /// Resolves a block height to its hash (`GET /api/block-height/{height}`,
    /// plain-text body). Throws `.notFound` if the height is beyond the tip.
    static func fetchBlockHash(height: Int) async throws -> String {
        let body = try await data("/api/block-height/\(height)")
        guard
            let hash = String(data: body, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
            hash.count == 64
        else { throw ExploreServiceError.notFound }
        return hash
    }

    /// Enriched block detail (`GET /api/v1/block/{hash}`), same model as the
    /// Dashboard's block screen.
    static func fetchBlock(hash: String) async throws -> BlockData {
        try await decode("/api/v1/block/\(hash)")
    }

    /// Full transaction (`GET /api/tx/{txid}`) including status, fee, in/outputs.
    static func fetchTx(txid: String) async throws -> TxDetail {
        try await decode("/api/tx/\(txid)")
    }

    /// One page (≤25) of full transactions in a block
    /// (`GET /api/block/{hash}/txs[/{startIndex}]`). `startIndex` must be a
    /// multiple of 25; the first page (index 0) includes the coinbase tx. Loaded
    /// on demand so opening a block costs nothing extra.
    static func fetchBlockTxs(hash: String, startIndex: Int = 0) async throws -> [TxDetail] {
        try await decode("/api/block/\(hash)/txs" + (startIndex > 0 ? "/\(startIndex)" : ""))
    }

    /// True only for a definitive HTTP 404 (the thing genuinely doesn't exist), as
    /// opposed to a timeout / connectivity / rate-limit error, which should be
    /// surfaced as "try again", not "not found".
    static func isNotFound(_ error: Error) -> Bool {
        if case WalletAPIError.httpError(404, _) = error { return true }
        if case ExploreServiceError.notFound = error { return true }
        return false
    }
}
