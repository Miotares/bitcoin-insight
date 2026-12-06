//
//  MempoolDetailView.swift
//  BitcoinWidgets
//
//  Live mempool size and fees (from NetworkStatsStore) plus the tx-count history.
//

import SwiftUI

struct MempoolDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    var body: some View {
        DetailScreen(title: "Mempool", isScrubbing: isScrubbingChart) {
            if let mempool = network.mempool {
                DetailHero(caption: "Mempool Transactions", value: Formatters.formatAmount(mempool.count))

                DetailStatGrid {
                    DetailStatCard(title: "Virtual Size", value: Formatters.formatVMB(mempool.vsize) + " vMB")
                    DetailStatCard(
                        title: "Total Fees",
                        value: Formatters.formatBTC(Double(mempool.totalFee) / Double(BitcoinConsensus.satsPerBTC))
                    )
                    // One block holds ~1 vMB, so the backlog in vMB ≈ blocks to clear it.
                    DetailStatCard(
                        title: "Blocks to Clear",
                        value: Formatters.formatDecimal(Double(mempool.vsize) / 1_000_000.0, fractionDigits: 1)
                    )
                    DetailStatCard(
                        title: "Min Fee",
                        value: network.fees?.minimumFee.map { "\($0) sat/vB" } ?? "-"
                    )
                }

                MempoolChart(isScrubbing: $isScrubbingChart)
                    .padding(.horizontal)
            } else {
                DetailPlaceholder(error: network.lastError) { Task { await network.refresh() } }
            }
        }
    }
}
