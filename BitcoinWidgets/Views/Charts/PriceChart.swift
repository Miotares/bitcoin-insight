//
//  PriceChart.swift
//  BitcoinWidgets
//
//  Historical BTC price in the preferred currency. The full history comes from
//  the shared HistoricalPriceStore (mempool ∪ Supabase daily, fetched once per
//  currency and shared with the Dashboard sparkline); ranges only filter it. The
//  24H range uses the store's dedicated intraday series instead.
//

import SwiftUI

struct PriceChart: View {
    /// Preferred currency code. A change re-fetches.
    let currency: String
    @Binding var isScrubbing: Bool

    init(currency: String, isScrubbing: Binding<Bool> = .constant(false)) {
        self.currency = currency
        self._isScrubbing = isScrubbing
    }

    enum Range: String, ChartRangeOption {
        case d1 = "24H", w1 = "1W", m1 = "1M", y1 = "1Y", all = "All"

        /// Lookback; nil = entire history.
        var window: TimeInterval? {
            switch self {
            case .d1:  return 24 * 3_600
            case .w1:  return 7 * 86_400
            case .m1:  return 30 * 86_400
            case .y1:  return 365 * 86_400
            case .all: return nil
            }
        }

        var xAxisFormat: Date.FormatStyle {
            switch self {
            case .d1:       return .dateTime.hour()
            case .w1, .m1:  return .dateTime.month(.abbreviated).day()
            case .y1:       return .dateTime.month(.abbreviated)
            case .all:      return .dateTime.year()
            }
        }

        var readoutFormat: Date.FormatStyle {
            switch self {
            case .d1: return .dateTime.hour().minute()
            case .w1: return .dateTime.month(.abbreviated).day().hour().minute()
            default:  return .dateTime.year().month(.abbreviated).day()
            }
        }
    }

    @State private var range: Range = .m1
    /// Full history for `currency`, ascending.
    @State private var series: [HistoricalPriceStore.Point] = []
    /// Trailing-24h intraday series backing "24H".
    @State private var intraday: [HistoricalPriceStore.Point] = []
    @State private var points: [ScrubPoint] = []
    @State private var isLoading = false
    @State private var failed = false
    @State private var selected: ScrubPoint?

    var body: some View {
        HistoryChartCard(
            title: "BTC PRICE · \(currency.uppercased())",
            range: $range,
            points: points,
            isLoading: isLoading,
            failed: failed,
            // "All" spans ~15 years; render it dense so the far past follows real
            // moves and the DB→mempool source switch is invisible.
            renderTarget: range == .all ? 1500 : 500,
            valueFormat: { Formatters.formatCurrency(value: $0, currencyCode: currency, fractionDigits: 0) },
            selected: $selected,
            isScrubbing: $isScrubbing
        )
        .onChange(of: range) { _, _ in
            failed = (range == .d1 ? intraday : series).isEmpty
            rebuildPoints()
        }
        .task(id: currency) { await load() }
    }

    private func rebuildPoints() {
        let source: [HistoricalPriceStore.Point]
        if range == .d1 {
            source = intraday
        } else {
            let window = series.trailing(range.window)
            // "All" mixes hourly recent data with daily far-past points; the LTTB
            // downsampler buckets by index, so collapse to one point per day first
            // or the hourly tail starves the far past.
            source = range == .all ? window.collapsedToDaily() : window
        }
        points = source.scrubPoints()
    }

    private func load() async {
        isLoading = true
        failed = false
        selected = nil
        isScrubbing = false
        // Both concurrently. The full history is usually a cache hit (the Dashboard
        // sparkline warmed it). Paint the non-24H range as soon as it lands.
        async let intradayTask = HistoricalPriceStore.shared.intraday24h(for: currency)

        series = await HistoricalPriceStore.shared.series(for: currency)
        if range != .d1 {
            failed = series.isEmpty
            rebuildPoints()
        }

        intraday = await intradayTask
        if range == .d1 {
            failed = intraday.isEmpty
            rebuildPoints()
        }
        isLoading = false
    }
}

// MARK: - Shared by PriceChart and MoscowTimeChart

extension Array where Element == HistoricalPriceStore.Point {
    /// The trailing `window` seconds before the last sample (all when nil).
    func trailing(_ window: TimeInterval?) -> [Element] {
        guard let window, let latest = last?.date else { return self }
        let cutoff = latest.addingTimeInterval(-window)
        return filter { $0.date >= cutoff }
    }

    /// One point per UTC day (the day's latest sample), ascending.
    func collapsedToDaily() -> [Element] {
        var byDay: [Int: Element] = [:]
        for point in self { byDay[Int(point.date.timeIntervalSince1970 / 86_400)] = point }
        return byDay.keys.sorted().compactMap { byDay[$0] }
    }

    func scrubPoints(_ value: (Element) -> Double = { $0.price }) -> [ScrubPoint] {
        enumerated().map { ScrubPoint(id: $0.offset, date: $0.element.date, value: value($0.element)) }
    }
}
