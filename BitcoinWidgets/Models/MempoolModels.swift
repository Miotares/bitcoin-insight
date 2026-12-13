//
//  MempoolModels.swift
//  BitcoinWidgets
//
//  Decoded mempool.space responses, in one place. Property names are Swift-style;
//  the API's snake_case keys are mapped with CodingKeys. Marked `nonisolated` so
//  they decode off the main actor too (HistoricalPriceStore, MempoolAPI).
//

import Foundation

/// `/api/v1/fees/recommended` (sat/vB).
nonisolated struct RecommendedFees: Decodable, Equatable, Sendable {
    let fastestFee: Int
    let halfHourFee: Int
    let hourFee: Int
    let economyFee: Int?
    let minimumFee: Int?

    /// Low / medium / high as the Dashboard shows them (1 h / 30 min / next block).
    var low: Int { hourFee }
    var medium: Int { halfHourFee }
    var high: Int { fastestFee }

    static let zero = RecommendedFees(fastestFee: 0, halfHourFee: 0, hourFee: 0, economyFee: nil, minimumFee: nil)
}

/// `/api/mempool`.
nonisolated struct MempoolInfo: Decodable, Equatable, Sendable {
    let count: Int
    /// Virtual size in vbytes.
    let vsize: Int
    /// Sum of all fees in sats.
    let totalFee: Int64

    enum CodingKeys: String, CodingKey {
        case count, vsize
        case totalFee = "total_fee"
    }
}

/// `/api/v1/difficulty-adjustment`.
nonisolated struct DifficultyAdjustment: Decodable, Equatable, Sendable {
    let progressPercent: Double
    /// Estimated change at the next retarget, in percent.
    let difficultyChange: Double
    /// Unix milliseconds.
    let estimatedRetargetDate: Double
    let remainingBlocks: Int
    let remainingTime: Double
    /// Change at the previous retarget, in percent.
    let previousRetarget: Double

    var estimatedRetarget: Date { Date(timeIntervalSince1970: estimatedRetargetDate / 1000) }
}

/// `/api/v1/mining/hashrate/{period}`.
nonisolated struct HashrateHistory: Decodable, Sendable {
    nonisolated struct Entry: Decodable, Sendable {
        let timestamp: Double
        let avgHashrate: Double
        var date: Date { Date(timeIntervalSince1970: timestamp) }
    }
    let hashrates: [Entry]
    let currentHashrate: Double
    let currentDifficulty: Double

    /// Mean of the daily averages in this window (0 when empty).
    var averageHashrate: Double {
        hashrates.isEmpty ? 0 : hashrates.map(\.avgHashrate).reduce(0, +) / Double(hashrates.count)
    }
}

/// `/api/v1/lightning/statistics/latest` → `latest`.
nonisolated struct LightningStats: Decodable, Equatable, Sendable {
    let channelCount: Int
    let nodeCount: Int
    /// Sats.
    let totalCapacity: Int64
    /// ppm.
    let avgFeeRate: Int
    /// Sats.
    let avgCapacity: Int

    var totalCapacityBTC: Double { Double(totalCapacity) / Double(BitcoinConsensus.satsPerBTC) }

    enum CodingKeys: String, CodingKey {
        case channelCount = "channel_count"
        case nodeCount = "node_count"
        case totalCapacity = "total_capacity"
        case avgFeeRate = "avg_fee_rate"
        case avgCapacity = "avg_capacity"
    }
}

/// One daily snapshot from `/api/v1/lightning/statistics/{period}`.
nonisolated struct LightningHistoryEntry: Decodable, Sendable {
    let added: Double            // Unix seconds
    let channelCount: Int
    let totalCapacity: Double    // sats
    let torNodes: Int
    let clearnetNodes: Int
    let unannouncedNodes: Int
    let clearnetTorNodes: Int

    var date: Date { Date(timeIntervalSince1970: added) }
    /// The history has no node_count, but the categories are disjoint, so their
    /// sum equals `/latest`'s node_count.
    var nodeCount: Int { clearnetNodes + torNodes + clearnetTorNodes + unannouncedNodes }

    enum CodingKeys: String, CodingKey {
        case added
        case channelCount = "channel_count"
        case totalCapacity = "total_capacity"
        case torNodes = "tor_nodes"
        case clearnetNodes = "clearnet_nodes"
        case unannouncedNodes = "unannounced_nodes"
        case clearnetTorNodes = "clearnet_tor_nodes"
    }
}

/// One sample from `/api/v1/statistics/{period}`. `count` is averaged for longer
/// periods, so it is a Double.
nonisolated struct MempoolStatEntry: Decodable, Sendable {
    let added: Double
    let count: Double
    var date: Date { Date(timeIntervalSince1970: added) }
}

/// One projected block from `/api/v1/fees/mempool-blocks` (also pushed live over
/// the websocket as `mempool-blocks`).
nonisolated struct ProjectedBlock: Decodable, Equatable, Sendable {
    /// [min, 10th, 25th, 50th, 75th, 90th, max] fee rates in sat/vB.
    let feeRange: [Double]
    let blockVSize: Double
    let nTx: Int
    let totalFees: Int
    let medianFee: Double
}

/// Minimal block header from `/api/v1/blocks`.
nonisolated struct BlockSummary: Decodable, Sendable {
    let id: String
    let height: Int
    let timestamp: TimeInterval
}

/// Enriched block from `/api/v1/block/{hash}` (also used by Explore).
nonisolated struct BlockData: Decodable, Sendable {
    let height: Int
    let timestamp: TimeInterval
    let txCount: Int
    let difficulty: Double
    let size: Int
    let weight: Int
    /// Subsidy + fees, in sats.
    let reward: Int
    let totalFees: Int
    let totalOutputs: Int
    let pool: String?
    let medianFee: Double?
    /// Sum of all outputs, in sats.
    let totalOut: Int

    var date: Date { Date(timeIntervalSince1970: timestamp) }

    private static func btc(_ sats: Int) -> Double { Double(sats) / Double(BitcoinConsensus.satsPerBTC) }
    var rewardBTC: Double { Self.btc(reward) }
    var totalFeesBTC: Double { Self.btc(totalFees) }
    var totalOutBTC: Double { Self.btc(totalOut) }
    /// Mean fee per transaction, in sats.
    var averageFeeSats: Int { txCount > 0 ? totalFees / txCount : 0 }
    /// Fees as a share of the block subsidy, in percent.
    var feeToSubsidyPercent: Double {
        let subsidy = reward - totalFees
        return subsidy > 0 ? Double(totalFees) / Double(subsidy) * 100 : 0
    }
    /// Median fee rate (sat/vB), rounded, e.g. "3 sat/vB".
    var medianFeeRateText: String? { medianFee.map { "\(Int($0.rounded())) sat/vB" } }

    private enum CodingKeys: String, CodingKey {
        case height, timestamp, difficulty, size, weight, extras
        case txCount = "tx_count"
    }

    private enum ExtrasKeys: String, CodingKey {
        case totalFees, totalOutputs, medianFee, totalOutputAmt, reward, pool
    }

    private enum PoolKeys: String, CodingKey {
        case name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        height = try container.decode(Int.self, forKey: .height)
        timestamp = try container.decode(TimeInterval.self, forKey: .timestamp)
        txCount = try container.decode(Int.self, forKey: .txCount)
        difficulty = try container.decodeIfPresent(Double.self, forKey: .difficulty) ?? 0
        size = try container.decode(Int.self, forKey: .size)
        weight = try container.decode(Int.self, forKey: .weight)

        // Block subsidy as a fallback when the enriched `extras.reward`
        // (subsidy + fees) is unavailable.
        let subsidyFallback = Int(BitcoinConsensus.subsidySats(at: height))

        // `reward` and `pool` live under `extras` on mempool.space, not at the top level.
        if let extras = try? container.nestedContainer(keyedBy: ExtrasKeys.self, forKey: .extras) {
            reward = try extras.decodeIfPresent(Int.self, forKey: .reward) ?? subsidyFallback
            if let poolContainer = try? extras.nestedContainer(keyedBy: PoolKeys.self, forKey: .pool) {
                pool = try poolContainer.decodeIfPresent(String.self, forKey: .name)
            } else {
                pool = nil
            }
            totalFees = try extras.decodeIfPresent(Int.self, forKey: .totalFees) ?? 0
            totalOutputs = try extras.decodeIfPresent(Int.self, forKey: .totalOutputs) ?? 0
            medianFee = try extras.decodeIfPresent(Double.self, forKey: .medianFee)
            totalOut = try extras.decodeIfPresent(Int.self, forKey: .totalOutputAmt) ?? 0
        } else {
            reward = subsidyFallback
            pool = nil
            totalFees = 0
            totalOutputs = 0
            medianFee = nil
            totalOut = 0
        }
    }
}
