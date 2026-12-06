//
//  FeesDetailView.swift
//  BitcoinWidgets
//
//  Opened by tapping the Network Fees card on the Dashboard. Shows the current
//  recommended fees (NetworkStatsStore) and the historical 3-line fee chart
//  (from the Supabase fees_history backend) under the boxes.
//

import SwiftUI

struct FeesDetailView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    private func rate(_ value: Int?) -> String { value.map { "\($0) sat/vB" } ?? "-" }

    var body: some View {
        let fees = network.fees
        DetailScreen(title: "Network Fees", isScrubbing: isScrubbingChart) {
            DetailHero(caption: "Fastest Fee", value: fees.map { "\($0.fastestFee)" } ?? "-", unit: "sat/vB")

            DetailStatGrid {
                DetailStatCard(title: "30 Min", value: rate(fees?.halfHourFee))
                DetailStatCard(title: "1 Hour", value: rate(fees?.hourFee))
                DetailStatCard(title: "Economy", value: rate(fees?.economyFee))
                DetailStatCard(title: "Minimum", value: rate(fees?.minimumFee))
            }

            FeesChart(isScrubbing: $isScrubbingChart)
                .padding(.horizontal)
        }
    }
}
