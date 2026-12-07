//
//  MoscowTimeChart.swift
//  BitcoinWidgets
//
//  Historical Moscow Time (sats per 1 US dollar = 1e8 / USD price) from the same
//  HistoricalPriceStore series PriceChart uses. Always USD: that is the definition
//  of Moscow Time, independent of the user's selected currency.
//

import SwiftUI

struct MoscowTimeChart: View {
    /// Moscow Time is defined in US dollars.
    private let currency = FiatCurrency.usd.code
    @Binding var isScrubbing: Bool

    init(isScrubbing: Binding<Bool> = .constant(false)) {
        self._isScrubbing = isScrubbing
    }

    enum Range: String, ChartRangeOption {
        case w1 = "1W", m1 = "1M", y1 = "1Y", all = "All"

        var window: TimeInterval? {
            switch self {
            case .w1:  return 7 * 86_400
            case .m1:  return 30 * 86_400
            case .y1:  return 365 * 86_400
            case .all: return nil
            }
        }

        var xAxisFormat: Date.FormatStyle {
            switch self {
            case .w1, .m1: return .dateTime.month(.abbreviated).day()
            case .y1:      return .dateTime.month(.abbreviated)
            case .all:     return .dateTime.year()
            }
        }

        var readoutFormat: Date.FormatStyle {
            switch self {
            case .w1: return .dateTime.month(.abbreviated).day().hour().minute()
            default:  return .dateTime.year().month(.abbreviated).day()
            }
        }
    }

    @State private var range: Range = .y1
    @State private var series: [HistoricalPriceStore.Point] = []
    @State private var points: [ScrubPoint] = []
    @State private var isLoading = false
    @State private var failed = false
    @State private var selected: ScrubPoint?

    var body: some View {
        HistoryChartCard(
            title: "MOSCOW TIME · \(currency.uppercased())",
            range: $range,
            points: points,
            isLoading: isLoading,
            failed: failed,
            valueFormat: { Formatters.formatAmount(Int($0.rounded())) + " sats" },
            selected: $selected,
            isScrubbing: $isScrubbing
        )
        .onChange(of: range) { _, _ in rebuildPoints() }
        .task { await load() }
    }

    private func rebuildPoints() {
        // The store only keeps positive prices, so the division is safe.
        points = series.trailing(range.window).scrubPoints { BitcoinConsensus.satsPerFiat(price: $0.price) }
    }

    private func load() async {
        isLoading = true
        failed = false
        selected = nil
        isScrubbing = false
        series = await HistoricalPriceStore.shared.series(for: currency)
        failed = series.isEmpty
        rebuildPoints()
        isLoading = false
    }
}
