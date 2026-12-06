//
//  DifficultyDetailView.swift
//  BitcoinWidgets
//
//  The upcoming difficulty adjustment (NetworkStatsStore) plus difficulty history.
//

import SwiftUI

struct DifficultyDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    var body: some View {
        DetailScreen(title: "Difficulty", isScrubbing: isScrubbingChart) {
            if let adjustment = network.difficultyAdjustment {
                DetailHero(
                    caption: "Estimated Adjustment",
                    value: Formatters.formatPercent(adjustment.difficultyChange),
                    color: adjustment.difficultyChange >= 0 ? Theme.Accent.up : Theme.Accent.down
                )

                DetailStatGrid {
                    DetailStatCard(title: "Remaining Blocks", value: Formatters.formatAmount(adjustment.remainingBlocks))
                    DetailStatCard(
                        title: "Period Progress",
                        value: Formatters.formatPercent(adjustment.progressPercent, fractionDigits: 1)
                    )
                }

                DetailList([
                    ("Estimated Date", Formatters.formatDate(adjustment.estimatedRetarget)),
                    ("Previous Retarget", Formatters.formatPercent(adjustment.previousRetarget)),
                ])

                DifficultyChart(isScrubbing: $isScrubbingChart)
                    .padding(.horizontal)
            } else {
                DetailPlaceholder(error: network.lastError) { Task { await network.refresh() } }
            }
        }
    }
}
