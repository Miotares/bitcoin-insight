//
//  MempoolChart.swift
//  BitcoinWidgets
//
//  Historical mempool transaction count (mempool.space /api/v1/statistics/{period}).
//

import SwiftUI

struct MempoolChart: View {
    @Binding var isScrubbing: Bool

    init(isScrubbing: Binding<Bool> = .constant(false)) {
        self._isScrubbing = isScrubbing
    }

    enum Range: String, RemoteChartRange {
        case h24 = "24H", w1 = "1W", m1 = "1M", y1 = "1Y"

        var xAxisFormat: Date.FormatStyle {
            switch self {
            case .h24: return .dateTime.hour()
            case .w1:  return .dateTime.weekday(.abbreviated)
            case .m1:  return .dateTime.month(.abbreviated).day()
            case .y1:  return .dateTime.month(.abbreviated)
            }
        }

        /// Short ranges include the time of day.
        var readoutFormat: Date.FormatStyle {
            switch self {
            case .h24, .w1: return .dateTime.month(.abbreviated).day().hour().minute()
            case .m1, .y1:  return .dateTime.year().month(.abbreviated).day()
            }
        }
    }

    var body: some View {
        RemoteHistoryChart(
            title: "MEMPOOL TRANSACTIONS",
            initialRange: Range.w1,
            isScrubbing: $isScrubbing,
            valueFormat: { Formatters.formatAmount(Int($0.rounded())) }
        ) { range in
            try await MempoolAPI.mempoolStatistics(period: range.apiPeriod).map { ($0.date, $0.count) }
        }
    }
}
