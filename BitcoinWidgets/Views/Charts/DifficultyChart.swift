//
//  DifficultyChart.swift
//  BitcoinWidgets
//
//  Historical mining difficulty (mempool.space
//  /api/v1/mining/difficulty-adjustments/{period}): one point per retarget
//  (~2 weeks apart), so 6M (~13 points) is the shortest window that reads as a trend.
//

import SwiftUI

struct DifficultyChart: View {
    @Binding var isScrubbing: Bool

    init(isScrubbing: Binding<Bool> = .constant(false)) {
        self._isScrubbing = isScrubbing
    }

    enum Range: String, RemoteChartRange {
        case m6 = "6M", y1 = "1Y", y2 = "2Y", y3 = "3Y"

        var xAxisFormat: Date.FormatStyle {
            switch self {
            case .m6, .y1: return .dateTime.month(.abbreviated)
            case .y2, .y3: return .dateTime.year()
            }
        }
    }

    var body: some View {
        RemoteHistoryChart(
            title: "DIFFICULTY HISTORY",
            initialRange: Range.y1,
            isScrubbing: $isScrubbing,
            valueFormat: Formatters.formatDifficulty
        ) { range in
            try await MempoolAPI.difficultyHistory(period: range.apiPeriod)
        }
    }
}
