//
//  HalvingDetailView.swift
//  BitcoinWidgets
//
//  Countdown to the next halving and the issuance figures around it, derived
//  from the live tip height (NetworkStatsStore) and BitcoinConsensus.
//

import SwiftUI

struct HalvingDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    private static let blocksPerDay = 144.0

    var body: some View {
        let height = network.blockHeight
        let blocksRemaining = BitcoinConsensus.blocksUntilHalving(at: height)
        let currentReward = BitcoinConsensus.subsidyBTC(at: height)
        let estimatedDate = Date().addingTimeInterval(Double(blocksRemaining) * BitcoinConsensus.targetBlockSpacing)
        let dailyIssuance = currentReward * Self.blocksPerDay
        let supply = BitcoinConsensus.supplyBTC(afterBlocks: height)
        let inflationRate = supply > 0 ? dailyIssuance * 365 / supply * 100 : 0

        DetailScreen(title: "Halving", isScrubbing: isScrubbingChart) {
            DetailHero(caption: "Blocks Remaining", value: height > 0 ? Formatters.formatAmount(blocksRemaining) : "-")

            DetailStatGrid {
                DetailStatCard(title: "Estimated Date", value: estimatedDate.formatted(date: .abbreviated, time: .omitted))
                DetailStatCard(
                    title: "Days Remaining",
                    value: Formatters.formatAmount(max(0, Int(estimatedDate.timeIntervalSinceNow / 86_400)))
                )
            }

            DetailList([
                ("Current Block Height", height > 0 ? Formatters.formatAmount(height) : String(localized: "Loading…")),
                ("Next Halving Height", Formatters.formatAmount(BitcoinConsensus.nextHalvingHeight(after: height))),
                ("Current Reward", Formatters.formatBTC(currentReward)),
                ("Daily Issuance", Formatters.formatBTC(dailyIssuance)),
                ("Inflation Rate", Formatters.formatPercent(inflationRate)),
                ("Next Reward", Formatters.formatBTC(currentReward / 2)),
            ])

            // The chart owns its header (the title swaps to the live readout while
            // scrubbing), so no separate heading here.
            if height > 0 {
                HalvingRewardChart(currentBlockHeight: height, isScrubbing: $isScrubbingChart)
                    .card(padding: Theme.Spacing.lg)
                    .padding(.horizontal)
            }
        }
    }
}
