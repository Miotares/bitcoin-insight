//
//  HashrateDetailView.swift
//  BitcoinWidgets
//
//  Live hashrate + difficulty (NetworkStatsStore), long-window averages and the
//  hashrate history chart.
//

import SwiftUI

struct HashrateDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    /// Average hashrate per mempool period ("3m", "6m", …). Historical windows
    /// barely move, so they're loaded once per visit instead of polled.
    @State private var averages: [String: Double] = [:]
    @State private var isScrubbingChart = false

    private static let periods: [(key: String, label: LocalizedStringKey)] = [
        ("6m", "6 Months Avg"), ("1y", "1 Year Avg"), ("2y", "2 Years Avg"), ("3y", "3 Years Avg"),
    ]

    private func average(_ period: String) -> String {
        averages[period].map(Formatters.formatHashrate) ?? "-"
    }

    var body: some View {
        DetailScreen(title: "Hashrate", isScrubbing: isScrubbingChart) {
            if network.hashrate > 0 {
                DetailHero(caption: "Current Hashrate", value: Formatters.formatHashrate(network.hashrate), size: 42)

                DetailStatGrid {
                    DetailStatCard(title: "Difficulty", value: Formatters.formatDifficulty(network.difficulty))
                    DetailStatCard(title: "3 Month Avg", value: average("3m"))
                }

                DetailList(Self.periods.map { ($0.label, average($0.key)) })

                HashrateChart(isScrubbing: $isScrubbingChart)
                    .padding(.horizontal)
            } else {
                DetailPlaceholder(error: network.lastError) { Task { await network.refresh() } }
            }
        }
        .task { await loadAverages() }
    }

    private func loadAverages() async {
        let periods = ["3m"] + Self.periods.map(\.key)
        averages = await withTaskGroup(of: (String, Double?).self) { group in
            for period in periods {
                group.addTask { (period, try? await MempoolAPI.hashrate(period: period).averageHashrate) }
            }
            var result: [String: Double] = [:]
            for await (period, value) in group {
                if let value { result[period] = value }
            }
            return result
        }
    }
}
