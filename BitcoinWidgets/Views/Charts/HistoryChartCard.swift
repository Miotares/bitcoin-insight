//
//  HistoryChartCard.swift
//  BitcoinWidgets
//
//  Shared chrome for every single-line history chart (price, Moscow Time,
//  hashrate, mempool, difficulty, Lightning): a header that doubles as the live
//  scrub readout, the loading / error placeholder, the ScrubbableLineChart and
//  the range picker. Each chart only supplies its data and formatting.
//
//  `RemoteHistoryChart` goes one step further for charts whose data is one
//  request per range (hashrate, mempool, difficulty): it owns the range state
//  and the load, so such a chart is just a title, ranges and a loader.
//
//  Scroll coexistence: ScrubbableLineChart reports scrubbing through
//  `isScrubbing`; the enclosing screen binds it and applies `.scrollDisabled`
//  so a drag can never be torn between scroll and selection.
//

import SwiftUI

/// A selectable time window of a history chart.
protocol ChartRangeOption: Hashable, Identifiable, CaseIterable where AllCases: RandomAccessCollection {
    /// Segment label, e.g. "1Y".
    var label: String { get }
    /// Tick labels on the x axis.
    var xAxisFormat: Date.FormatStyle { get }
    /// Date shown next to the scrubbed value.
    var readoutFormat: Date.FormatStyle { get }
}

extension ChartRangeOption {
    var readoutFormat: Date.FormatStyle { .dateTime.year().month(.abbreviated).day() }
}

extension ChartRangeOption where Self: RawRepresentable, RawValue == String {
    var id: String { rawValue }
    var label: String { rawValue }
}

/// A range that maps 1:1 to a mempool.space period string ("1m", "3y", …).
protocol RemoteChartRange: ChartRangeOption {
    var apiPeriod: String { get }
}

extension RemoteChartRange where Self: RawRepresentable, RawValue == String {
    var apiPeriod: String { rawValue.lowercased() }
}

// MARK: - Chrome

struct HistoryChartCard<Range: ChartRangeOption, Controls: View>: View {
    let title: LocalizedStringKey
    @Binding var range: Range
    let points: [ScrubPoint]
    let isLoading: Bool
    let failed: Bool
    var renderTarget: Int = 500
    let valueFormat: (Double) -> String
    @Binding var selected: ScrubPoint?
    @Binding var isScrubbing: Bool
    /// Extra pickers between the chart and the range picker (Lightning's metric).
    @ViewBuilder var controls: () -> Controls

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            header

            chart
                .frame(height: 200)

            controls()

            Picker("Range", selection: $range) {
                // Range labels ("1Y", "All", …) are catalog keys added by hand.
                ForEach(Array(Range.allCases)) { Text(LocalizedStringKey($0.label)).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .card()
        .onChange(of: range) { _, _ in
            selected = nil
            isScrubbing = false
        }
    }

    // Fixed-height, single-line crossfade so swapping the title for the scrub
    // readout never reflows the layout.
    private var header: some View {
        ZStack(alignment: .leading) {
            Text(title)
                .font(.caption)
                .fontWeight(.bold)
                .tracking(2)
                .foregroundStyle(.secondary)
                .opacity(selected == nil ? 1 : 0)

            if let selected {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.sm) {
                    Text(valueFormat(selected.value))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                    Text(selected.date, format: range.readoutFormat)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .transition(.opacity)
            }
        }
        .frame(height: 24, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.18), value: selected)
    }

    @ViewBuilder
    private var chart: some View {
        if points.isEmpty {
            ZStack {
                if isLoading {
                    ProgressView()
                } else if failed {
                    VStack(spacing: Theme.Spacing.sm) {
                        Image(systemName: "wifi.exclamationmark")
                            .foregroundStyle(.secondary)
                        Text("Couldn't load chart")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            ScrubbableLineChart(
                points: points,
                accent: .bitcoinOrange,
                xAxisFormat: range.xAxisFormat,
                renderTarget: renderTarget,
                valueFormat: valueFormat,
                onSelectionChange: { selected = $0 },
                onScrubbingChange: { isScrubbing = $0 }
            )
        }
    }
}

extension HistoryChartCard where Controls == EmptyView {
    init(
        title: LocalizedStringKey,
        range: Binding<Range>,
        points: [ScrubPoint],
        isLoading: Bool,
        failed: Bool,
        renderTarget: Int = 500,
        valueFormat: @escaping (Double) -> String,
        selected: Binding<ScrubPoint?>,
        isScrubbing: Binding<Bool>
    ) {
        self.init(
            title: title, range: range, points: points, isLoading: isLoading, failed: failed,
            renderTarget: renderTarget, valueFormat: valueFormat,
            selected: selected, isScrubbing: isScrubbing, controls: { EmptyView() }
        )
    }
}

// MARK: - Helpers

extension ScrubPoint {
    /// Sorts `(date, value)` samples ascending and numbers them for the chart.
    static func series(_ samples: [(date: Date, value: Double)]) -> [ScrubPoint] {
        samples
            .sorted { $0.date < $1.date }
            .enumerated()
            .map { ScrubPoint(id: $0.offset, date: $0.element.date, value: $0.element.value) }
    }
}

// MARK: - One request per range

struct RemoteHistoryChart<Range: RemoteChartRange>: View {
    let title: LocalizedStringKey
    let valueFormat: (Double) -> String
    let load: (Range) async throws -> [(date: Date, value: Double)]
    @Binding var isScrubbing: Bool

    @State private var range: Range
    @State private var points: [ScrubPoint] = []
    @State private var isLoading = false
    @State private var failed = false
    @State private var selected: ScrubPoint?

    init(
        title: LocalizedStringKey,
        initialRange: Range,
        isScrubbing: Binding<Bool>,
        valueFormat: @escaping (Double) -> String,
        load: @escaping (Range) async throws -> [(date: Date, value: Double)]
    ) {
        self.title = title
        self.valueFormat = valueFormat
        self.load = load
        self._isScrubbing = isScrubbing
        self._range = State(initialValue: initialRange)
    }

    var body: some View {
        HistoryChartCard(
            title: title,
            range: $range,
            points: points,
            isLoading: isLoading,
            failed: failed,
            valueFormat: valueFormat,
            selected: $selected,
            isScrubbing: $isScrubbing
        )
        // Re-runs (and cancels the previous load) whenever the range changes.
        .task(id: range) { await reload(range) }
    }

    private func reload(_ requested: Range) async {
        isLoading = true
        failed = false
        do {
            let samples = try await load(requested)
            guard requested == range else { return }
            points = ScrubPoint.series(samples)
            selected = nil
            isScrubbing = false
        } catch {
            // A range switch cancels this load; the new one owns the state now.
            guard requested == range, !Task.isCancelled else { return }
            failed = true
        }
        isLoading = false
    }
}
