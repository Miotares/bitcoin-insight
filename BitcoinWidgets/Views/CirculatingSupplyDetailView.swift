//
//  CirculatingSupplyDetailView.swift
//  BitcoinWidgets
//
//  Coins issued so far and the emission schedule, derived from the live tip
//  height (NetworkStatsStore) and BitcoinConsensus.
//

import SwiftUI

struct CirculatingSupplyDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    var body: some View {
        let supply = network.circulatingSupply
        DetailScreen(title: "Supply", isScrubbing: isScrubbingChart) {
            DetailHero(
                caption: "Circulating Supply",
                value: Formatters.formatAmount(Int(supply)),
                subtitle: "Bitcoin",
                subtitleFont: .headline
            )

            DetailStatGrid {
                DetailStatCard(title: "Percentage Mined", value: Formatters.formatPercent(network.supplyPercent, fractionDigits: 4))
                DetailStatCard(title: "Left to Mine", value: Formatters.formatAmount(Int(BitcoinConsensus.maxSupplyBTC - supply)))
            }

            // The chart owns its header (the title swaps to the live readout while
            // scrubbing), so no separate heading here.
            if network.blockHeight > 0 {
                HalvingChart(currentBlockHeight: network.blockHeight, isScrubbing: $isScrubbingChart)
                    .card(padding: Theme.Spacing.lg)
                    .padding(.horizontal)
            }
        }
    }
}
