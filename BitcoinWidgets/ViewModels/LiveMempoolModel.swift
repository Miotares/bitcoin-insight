//
//  LiveMempoolModel.swift
//  BitcoinWidgets
//
//  State behind the live mempool view in the Explore tab: the queue of
//  projected blocks and the packed transactions of the one being watched,
//  plus the short-lived animation bookkeeping (tiles dropping in, fading out,
//  the whole block sinking away when it gets mined).
//
//  It owns no socket. `ExploreViewModel` runs the one websocket of the tab and
//  hands the frames in here; this model tells it when a fresh snapshot is needed.
//  Kept separate from `ExploreViewModel` so the per-second updates only redraw
//  the mempool section, not the whole tab.
//

import Foundation
import Combine

@MainActor
final class LiveMempoolModel: ObservableObject {

    /// Projected blocks, next one first (`mempool-blocks`).
    @Published private(set) var upcoming: [ProjectedBlock] = []
    /// Which projected block the grid shows.
    @Published private(set) var selectedIndex = 0
    /// Bumped on every change of the grid, so the canvas redraws.
    @Published private(set) var revision = 0
    @Published private(set) var hasSnapshot = false
    /// Live view is off in Low Power Mode; only the block feed keeps running.
    @Published var isPaused = ProcessInfo.processInfo.isLowPowerModeEnabled

    /// Only the first few projected blocks can be watched. The last one is a
    /// catch-all for the rest of the mempool and can hold tens of thousands of
    /// transactions, too heavy to stream.
    static let watchableBlocks = 4

    private(set) var state = NextBlockState()
    /// txid → when it landed, for the drop-in animation.
    private(set) var arrivals: [String: Date] = [:]
    private(set) var departures: [Departure] = []
    /// Fee-rate span of the current snapshot, for the tile brightness.
    private var rateScale: (low: Double, high: Double) = (1, 10)
    /// Sorted fee rates of the current snapshot, for the rank part of the brightness.
    private var sortedRates: [Double] = []

    /// Deltas are ignored between a block being mined (or a selection change)
    /// and the fresh snapshot, so they can't land on a stale grid.
    private var awaitingSnapshot = true
    private var lastResync = Date.distantPast
    private var settleTask: Task<Void, Never>?

    struct Departure {
        let tile: NextBlockState.Tile
        let rate: Double
        let start: Date
        /// True when the block was mined (sinks away), false when the tx was
        /// pushed out or replaced (fades in place).
        let mined: Bool
    }

    enum Timing {
        static let drop: TimeInterval = 0.45
        static let glow: TimeInterval = 1.4
        static let fade: TimeInterval = 0.35
        static let sink: TimeInterval = 0.9
    }

    // MARK: - Ingest

    /// Returns true when the grid has drifted from the server's count and a new
    /// snapshot should be requested (rate-limited).
    func ingest(upcoming blocks: [ProjectedBlock]) -> Bool {
        upcoming = blocks
        if selectedIndex >= min(blocks.count, Self.watchableBlocks), selectedIndex > 0 {
            selectedIndex = 0
            awaitingSnapshot = true
            return true
        }
        guard hasSnapshot, !awaitingSnapshot, selectedIndex < blocks.count else { return false }
        let expected = blocks[selectedIndex].nTx
        let drift = abs(state.count - expected)
        guard drift > max(50, expected / 10), Date().timeIntervalSince(lastResync) > 120 else { return false }
        lastResync = Date()
        awaitingSnapshot = true
        return true
    }

    func ingest(_ frame: ProjectedBlockTransactions) {
        guard frame.index == selectedIndex else { return }
        let now = Date()
        prune(now)
        if let snapshot = frame.blockTransactions {
            let isFirst = !hasSnapshot
            let placed = state.load(snapshot)
            updateRateScale()
            awaitingSnapshot = false
            hasSnapshot = true
            // Rows fill bottom-up in a short wave, like the block being poured in.
            arrivals = [:]
            for txid in placed {
                guard let tile = state.tiles[txid] else { continue }
                let delay = Double(tile.row) / Double(state.side) * (isFirst ? 0.6 : 0.4)
                arrivals[txid] = now.addingTimeInterval(delay)
            }
        } else if let delta = frame.delta, !awaitingSnapshot {
            let result = state.apply(delta)
            for txid in result.placed { arrivals[txid] = now }
            for gone in result.removed {
                departures.append(Departure(tile: gone.tile, rate: gone.rate, start: now, mined: false))
            }
        } else {
            return
        }
        changed()
    }

    /// A new block was found: the current grid sinks away, and the caller asks
    /// for a fresh snapshot of the new projected block.
    func blockMined() {
        let now = Date()
        departures = state.tiles.map { txid, tile in
            Departure(tile: tile, rate: state.txs[txid]?.rate ?? 0, start: now, mined: true)
        }
        arrivals = [:]
        state = NextBlockState()
        awaitingSnapshot = true
        changed()
    }

    func select(_ index: Int) {
        guard index != selectedIndex, index < Self.watchableBlocks else { return }
        selectedIndex = index
        awaitingSnapshot = true
    }

    /// The socket closed. Keep the picture, but wait for a fresh snapshot.
    func socketClosed() {
        awaitingSnapshot = true
    }

    // MARK: - Drawing helpers

    /// Brightness of a tile, 0.2 for the cheapest to 1 for the most expensive
    /// transaction of the block. Half of it is the fee rate on a log scale (rates
    /// span orders of magnitude), half its rank in the block, so the block keeps
    /// a visible gradient even when nearly all fees sit at the same low rate.
    func opacity(forRate rate: Double) -> Double {
        let low = log(rateScale.low), high = log(rateScale.high)
        let value = high > low ? (log(max(rate, rateScale.low)) - low) / (high - low) : 0.5
        let rank = sortedRates.isEmpty ? 0.5 : Double(lowerBound(of: rate)) / Double(sortedRates.count)
        return 0.2 + 0.8 * (0.5 * min(max(value, 0), 1) + 0.5 * rank)
    }

    /// Number of snapshot rates below `rate` (binary search).
    private func lowerBound(of rate: Double) -> Int {
        var lo = 0, hi = sortedRates.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if sortedRates[mid] < rate { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    func isAnimating(at date: Date) -> Bool {
        arrivals.values.contains { date.timeIntervalSince($0) < Timing.glow }
            || departures.contains { date.timeIntervalSince($0.start) < Timing.sink + 0.3 }
    }

    // MARK: - Private

    private func updateRateScale() {
        let rates = state.txs.values.map(\.rate).filter { $0 > 0 }.sorted()
        sortedRates = rates
        guard !rates.isEmpty else { return }
        // 5th to 95th percentile, so one 500 sat/vB outlier doesn't dim everything else.
        let low = max(rates[rates.count / 20], 0.01)
        let high = max(rates[rates.count * 19 / 20], low * 1.5)
        rateScale = (low, high)
    }

    private func prune(_ now: Date) {
        arrivals = arrivals.filter { now.timeIntervalSince($0.value) < Timing.glow }
        departures.removeAll { now.timeIntervalSince($0.start) > Timing.sink + 0.3 }
    }

    /// Publishes a change, and one more once the animations have played out, so
    /// the canvas's timeline can pause instead of ticking until the next frame.
    private func changed() {
        revision &+= 1
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64((Timing.glow + 0.7) * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.prune(Date())
            self.revision &+= 1
        }
    }
}
