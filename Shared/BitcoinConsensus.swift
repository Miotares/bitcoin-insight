//
//  BitcoinConsensus.swift
//  Shared (app + widget extension)
//
//  Consensus constants and the supply / halving math derived from them, in one
//  place for the app and the widgets. Amounts are computed in satoshis with the
//  same right shift Bitcoin Core uses for the block subsidy, so the supply is exact
//  instead of accumulating Double rounding.
//

import Foundation

nonisolated enum BitcoinConsensus {
    static let halvingInterval = 210_000
    static let satsPerBTC: Int64 = 100_000_000
    static let maxSupplyBTC: Double = 21_000_000
    static let initialSubsidySats: Int64 = 50 * satsPerBTC
    /// Target spacing between blocks, used for rough ETAs.
    static let targetBlockSpacing: TimeInterval = 10 * 60

    /// Halving epoch a block at `height` belongs to (0 = first 210,000 blocks).
    static func epoch(at height: Int) -> Int { max(0, height) / halvingInterval }

    /// Block subsidy in sats for a block at `height` (50 BTC >> epoch).
    static func subsidySats(at height: Int) -> Int64 {
        let e = epoch(at: height)
        return e >= 64 ? 0 : initialSubsidySats >> e
    }

    static func subsidyBTC(at height: Int) -> Double {
        Double(subsidySats(at: height)) / Double(satsPerBTC)
    }

    /// Coins issued by the first `height` blocks, in sats.
    static func supplySats(afterBlocks height: Int) -> Int64 {
        var remaining = max(0, height)
        var supply: Int64 = 0
        var epoch = 0
        while remaining > 0, epoch < 64 {
            let blocks = min(remaining, halvingInterval)
            supply += Int64(blocks) * (initialSubsidySats >> epoch)
            remaining -= blocks
            epoch += 1
        }
        return supply
    }

    static func supplyBTC(afterBlocks height: Int) -> Double {
        Double(supplySats(afterBlocks: height)) / Double(satsPerBTC)
    }

    /// Share of the 21M cap issued after `height` blocks, in percent.
    static func supplyPercent(afterBlocks height: Int) -> Double {
        supplyBTC(afterBlocks: height) / maxSupplyBTC * 100
    }

    static func blocksIntoEpoch(at height: Int) -> Int { max(0, height) % halvingInterval }

    static func blocksUntilHalving(at height: Int) -> Int {
        halvingInterval - blocksIntoEpoch(at: height)
    }

    static func nextHalvingHeight(after height: Int) -> Int {
        (epoch(at: height) + 1) * halvingInterval
    }

    /// Progress through the current halving epoch, 0...1.
    static func halvingProgress(at height: Int) -> Double {
        Double(blocksIntoEpoch(at: height)) / Double(halvingInterval)
    }

    /// Sats you get for one unit of fiat at `price` (Moscow Time). 0 for no price.
    static func satsPerFiat(price: Double) -> Double {
        price > 0 ? Double(satsPerBTC) / price : 0
    }
}
