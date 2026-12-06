//
//  HashrateChart.swift
//  BitcoinWidgets
//
//  Historical network hashrate (mempool.space /api/v1/mining/hashrate/{period},
//  daily resolution). "7d" is not a valid period (it falls back to all-time),
//  so 1M is the shortest window.
//

import SwiftUI

struct HashrateChart: View {
    @Binding var isScrubbing: Bool

    init(isScrubbing: Binding<Bool> = .constant(false)) {
        self._isScrubbing = isScrubbing
    }

    enum Range: String, RemoteChartRange {
        case m1 = "1M", m3 = "3M", y1 = "1Y", y3 = "3Y"

        var xAxisFormat: Date.FormatStyle {
            switch self {
            case .m1, .m3: return .dateTime.month(.abbreviated).day()
            case .y1:      return .dateTime.month(.abbreviated)
            case .y3:      return .dateTime.year()
            }
        }
    }

    var body: some View {
        RemoteHistoryChart(
            title: "HASHRATE HISTORY",
            initialRange: Range.y1,
            isScrubbing: $isScrubbing,
            valueFormat: Formatters.formatHashrate
        ) { range in
            try await MempoolAPI.hashrate(period: range.apiPeriod).hashrates.map { ($0.date, $0.avgHashrate) }
        }
    }
}
