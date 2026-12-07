//
//  LightningChart.swift
//  BitcoinWidgets
//
//  Historical Lightning Network chart with a metric toggle (Capacity / Channels
//  / Nodes), from mempool.space /api/v1/lightning/statistics/{period} (daily
//  snapshots). One fetch carries all metrics, so switching metric only re-maps
//  the cached entries. `points` stays in @State (rebuilt on data/metric change,
//  never per scrub tick).
//

import SwiftUI

struct LightningChart: View {
    @Binding var isScrubbing: Bool

    init(isScrubbing: Binding<Bool> = .constant(false)) {
        self._isScrubbing = isScrubbing
    }

    enum Metric: String, CaseIterable, Identifiable {
        case capacity = "Capacity"
        case channels = "Channels"
        case nodes = "Nodes"

        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .capacity: return "LIGHTNING CAPACITY"
            case .channels: return "CHANNEL COUNT"
            case .nodes:    return "NODE COUNT"
            }
        }

        func value(_ e: LightningHistoryEntry) -> Double {
            switch self {
            case .capacity: return e.totalCapacity / Double(BitcoinConsensus.satsPerBTC)
            case .channels: return Double(e.channelCount)
            case .nodes:    return Double(e.nodeCount)
            }
        }

        func format(_ v: Double) -> String {
            switch self {
            case .capacity:         return Formatters.formatLightningBTC(v)
            case .channels, .nodes: return Formatters.formatAmount(Int(v.rounded()))
            }
        }
    }

    /// Daily snapshots only, so 24h/1w return nothing; 1M is the shortest.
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

    @State private var metric: Metric = .capacity
    @State private var range: Range = .y1
    @State private var entries: [LightningHistoryEntry] = []
    @State private var points: [ScrubPoint] = []
    @State private var isLoading = false
    @State private var failed = false
    @State private var selected: ScrubPoint?

    var body: some View {
        HistoryChartCard(
            title: metric.title,
            range: $range,
            points: points,
            isLoading: isLoading,
            failed: failed,
            valueFormat: metric.format,
            selected: $selected,
            isScrubbing: $isScrubbing
        ) {
            Picker("Metric", selection: $metric) {
                ForEach(Metric.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .onChange(of: metric) { _, _ in
            // Same data, different series: re-map only, no fetch.
            selected = nil
            isScrubbing = false
            rebuildPoints()
        }
        .task(id: range) { await load(range) }
    }

    private func rebuildPoints() {
        points = ScrubPoint.series(entries.map { ($0.date, metric.value($0)) })
    }

    private func load(_ requested: Range) async {
        isLoading = true
        failed = false
        do {
            let fetched = try await MempoolAPI.lightningHistory(period: requested.apiPeriod)
            guard requested == range else { return }
            entries = fetched
            rebuildPoints()
            selected = nil
            isScrubbing = false
        } catch {
            guard requested == range, !Task.isCancelled else { return }
            failed = true
        }
        isLoading = false
    }
}
