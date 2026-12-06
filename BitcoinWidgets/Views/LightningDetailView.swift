//
//  LightningDetailView.swift
//  BitcoinWidgets
//
//  Live Lightning Network totals (NetworkStatsStore) plus their history.
//

import SwiftUI

struct LightningDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    var body: some View {
        DetailScreen(title: "Lightning", isScrubbing: isScrubbingChart) {
            if let stats = network.lightning {
                DetailHero(
                    caption: "Total Capacity",
                    value: Formatters.formatLightningBTC(stats.totalCapacityBTC),
                    size: 42
                )

                DetailStatGrid {
                    DetailStatCard(title: "Channel Count", value: Formatters.formatAmount(stats.channelCount))
                    DetailStatCard(title: "Node Count", value: Formatters.formatAmount(stats.nodeCount))
                }

                DetailList([
                    ("Avg Capacity", Formatters.formatAmount(stats.avgCapacity) + " sats"),
                    ("Avg Fee Rate", Formatters.formatAmount(stats.avgFeeRate) + " ppm"),
                ])

                LightningChart(isScrubbing: $isScrubbingChart)
                    .padding(.horizontal)
            } else {
                DetailPlaceholder(error: network.lastError) { Task { await network.refresh() } }
            }
        }
    }
}
