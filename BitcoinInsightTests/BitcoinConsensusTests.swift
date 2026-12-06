//
//  BitcoinConsensusTests.swift
//  BitcoinInsightTests
//

import Testing
@testable import BitcoinWidgets

struct BitcoinConsensusTests {

    @Test func subsidyHalvesEveryEpoch() {
        #expect(BitcoinConsensus.subsidySats(at: 0) == 5_000_000_000)
        #expect(BitcoinConsensus.subsidySats(at: 209_999) == 5_000_000_000)
        #expect(BitcoinConsensus.subsidySats(at: 210_000) == 2_500_000_000)
        #expect(BitcoinConsensus.subsidySats(at: 840_000) == 312_500_000)
        #expect(BitcoinConsensus.subsidyBTC(at: 840_000) == 3.125)
        // Bitcoin Core: the subsidy is 0 from the 64th halving on.
        #expect(BitcoinConsensus.subsidySats(at: 64 * 210_000) == 0)
    }

    @Test func supplyIsExactInSats() {
        #expect(BitcoinConsensus.supplySats(afterBlocks: 0) == 0)
        #expect(BitcoinConsensus.supplySats(afterBlocks: 210_000) == 210_000 * 5_000_000_000)
        // After the 4th halving (block 840,000): 19,687,500 BTC.
        #expect(BitcoinConsensus.supplySats(afterBlocks: 840_000) == 1_968_750_000_000_000)
        // Final supply is 20,999,999.9769 BTC, just under the 21M cap.
        let final = BitcoinConsensus.supplySats(afterBlocks: 70 * 210_000)
        #expect(final == 2_099_999_997_690_000)
        #expect(BitcoinConsensus.supplyPercent(afterBlocks: 70 * 210_000) < 100)
    }

    @Test func halvingCountdown() {
        #expect(BitcoinConsensus.blocksIntoEpoch(at: 840_000) == 0)
        #expect(BitcoinConsensus.blocksUntilHalving(at: 840_000) == 210_000)
        #expect(BitcoinConsensus.blocksUntilHalving(at: 1_049_999) == 1)
        #expect(BitcoinConsensus.nextHalvingHeight(after: 900_000) == 1_050_000)
        #expect(BitcoinConsensus.halvingProgress(at: 945_000) == 0.5)
    }

    @Test func moscowTime() {
        #expect(BitcoinConsensus.satsPerFiat(price: 100_000) == 1_000)
        #expect(BitcoinConsensus.satsPerFiat(price: 0) == 0)
    }
}
