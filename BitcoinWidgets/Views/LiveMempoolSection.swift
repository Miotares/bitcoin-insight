//
//  LiveMempoolSection.swift
//  BitcoinWidgets
//
//  The live mempool on the Explore tab, above the block feed: a queue of the
//  projected blocks and the watched block as a square of transaction tiles.
//  Each tile's area follows the tx's vsize, its brightness its fee rate. New
//  transactions drop in and glow briefly, pushed-out ones fade, and when a
//  block is found the whole square sinks away toward the feed below while the
//  new block appears at the top of it.
//

import SwiftUI

struct LiveMempoolSection: View {
    @ObservedObject var model: LiveMempoolModel
    let onSelect: (Int) -> Void
    let onOpenTx: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            header

            if model.isPaused {
                Text("Live mempool pauses in Low Power Mode.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: Theme.Spacing.lg)
                    .padding(.horizontal, Theme.Spacing.xl)
            } else {
                queue
                blockCard
            }
        }
    }

    private var header: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Text("MEMPOOL")
                .font(.caption)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)
                .tracking(1.5)
            Circle()
                .fill(model.hasSnapshot && !model.isPaused ? Color.green : Color.secondary)
                .frame(width: 7, height: 7)
                .opacity(0.9)
            Spacer()
        }
        .padding(.horizontal, Theme.Spacing.xl)
    }

    // MARK: - Queue of projected blocks

    private var queue: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                ForEach(Array(model.upcoming.enumerated()), id: \.offset) { index, block in
                    QueueTile(
                        block: block,
                        minutes: (index + 1) * 10,
                        isSelected: index == model.selectedIndex,
                        isWatchable: index < LiveMempoolModel.watchableBlocks
                    ) {
                        onSelect(index)
                    }
                }
            }
            .padding(.horizontal, Theme.Spacing.xl)
        }
        .frame(height: model.upcoming.isEmpty ? 0 : nil)
        .animation(.snappy, value: model.selectedIndex)
    }

    // MARK: - Watched block

    private var selectedBlock: ProjectedBlock? {
        model.upcoming.indices.contains(model.selectedIndex) ? model.upcoming[model.selectedIndex] : nil
    }

    private var blockCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            HStack(alignment: .firstTextBaseline) {
                Group {
                    if model.selectedIndex == 0 {
                        Text("Next Block")
                    } else {
                        Text("~\((model.selectedIndex + 1) * 10) min")
                    }
                }
                .font(.sectionHeader)
                Spacer()
                if let block = selectedBlock {
                    Text(verbatim: Formatters.formatVMB(Int(block.blockVSize)) + " vMB")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            NextBlockCanvas(model: model, onTapTx: onOpenTx)
                .accessibilityElement()
                .accessibilityLabel(Text("Projected block with \(Formatters.formatAmount(selectedBlock?.nTx ?? model.state.count)) transactions"))

            if let block = selectedBlock {
                HStack(alignment: .top) {
                    stat("Transactions", Formatters.formatAmount(block.nTx))
                    Spacer()
                    stat("Median Fee", "~" + MempoolFeeFormat.rate(block.medianFee) + " sat/vB")
                    Spacer()
                    stat("Total Fees", Formatters.formatBTC(Double(block.totalFees) / Double(BitcoinConsensus.satsPerBTC)))
                }
            }
        }
        .card()
        .padding(.horizontal, Theme.Spacing.xl)
    }

    private func stat(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.cardLabel)
                .foregroundStyle(.secondary)
            Text(verbatim: value)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}

// MARK: - Queue tile

/// One projected block in the queue: fill level as an orange level rising from
/// the bottom, the median fee on top. Tapping watches that block.
private struct QueueTile: View {
    let block: ProjectedBlock
    let minutes: Int
    let isSelected: Bool
    let isWatchable: Bool
    let action: () -> Void

    private let edge: CGFloat = 64

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.xs) {
                ZStack(alignment: .bottom) {
                    Theme.Surface.fill
                    Color.bitcoinOrange
                        .opacity(isSelected ? 0.55 : 0.2)
                        .frame(height: edge * min(max(block.blockVSize / 1_000_000, 0.04), 1))
                    VStack(spacing: 0) {
                        Text(verbatim: "~" + MempoolFeeFormat.rate(block.medianFee))
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .foregroundStyle(.primary)
                        Text(verbatim: "sat/vB")
                            .font(.unit)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: edge, height: edge)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))

                Text("~\(minutes) min")
                    .font(.caption2)
                    .foregroundStyle(isSelected ? Color.bitcoinOrange : .secondary)
            }
        }
        .buttonStyle(CardButtonStyle())
        .disabled(!isWatchable)
        .opacity(isWatchable ? 1 : 0.5)
    }
}

// MARK: - Block canvas

/// The watched block as a square of tiles, drawn in one Canvas. The timeline
/// only ticks while an animation is playing.
private struct NextBlockCanvas: View {
    @ObservedObject var model: LiveMempoolModel
    let onTapTx: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !model.isAnimating(at: .now))) { timeline in
                Canvas { context, size in
                    draw(in: &context, size: size, now: timeline.date)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                tap(at: location, size: geo.size)
            }
            .overlay {
                if !model.hasSnapshot && model.state.tiles.isEmpty {
                    ProgressView()
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func tap(at location: CGPoint, size: CGSize) {
        let side = model.state.side
        let cell = size.width / CGFloat(side)
        guard cell > 0 else { return }
        let col = Int(location.x / cell)
        let row = side - 1 - Int(location.y / cell)
        if let txid = model.state.txid(atCol: col, row: row) {
            onTapTx(txid)
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, now: Date) {
        let bounds = CGRect(origin: .zero, size: size)
        let blockShape = Path(roundedRect: bounds, cornerRadius: 6, style: .continuous)
        context.fill(blockShape, with: .color(.white.opacity(0.04)))
        context.clip(to: blockShape)

        let state = model.state
        let cell = size.width / CGFloat(state.side)
        let gap: CGFloat = cell >= 4 ? 0.8 : 0.4

        func rect(_ tile: NextBlockState.Tile) -> CGRect {
            CGRect(
                x: CGFloat(tile.col) * cell + gap / 2,
                y: size.height - CGFloat(tile.row + tile.size) * cell + gap / 2,
                width: CGFloat(tile.size) * cell - gap,
                height: CGFloat(tile.size) * cell - gap
            )
        }

        // Tiles are batched into one path per brightness step, so a block of a
        // few thousand transactions costs a handful of fills per frame.
        let steps = 24
        var paths = [Path](repeating: Path(), count: steps + 1)
        func add(_ r: CGRect, opacity: Double) {
            let step = Int((min(max(opacity, 0), 1) * Double(steps)).rounded())
            guard step > 0 else { return }
            paths[step].addRect(r)
        }

        for (txid, tile) in state.tiles {
            let base = model.opacity(forRate: state.txs[txid]?.rate ?? 0)
            var r = rect(tile)
            var opacity = base
            if let born = model.arrivals[txid] {
                let age = now.timeIntervalSince(born)
                guard age >= 0 else { continue } // still waiting for its turn in the fill wave
                if age < LiveMempoolModel.Timing.glow {
                    let drop = easeOut(age / LiveMempoolModel.Timing.drop)
                    if !reduceMotion { r = r.offsetBy(dx: 0, dy: -(1 - drop) * cell * 6) }
                    // Lands at full brightness, then settles to its fee-rate shade.
                    let glow = 1 - min(age / LiveMempoolModel.Timing.glow, 1)
                    opacity = drop * (base + (1 - base) * glow)
                }
            }
            add(r, opacity: opacity)
        }

        for gone in model.departures {
            let base = model.opacity(forRate: gone.rate)
            var r = rect(gone.tile)
            let age = now.timeIntervalSince(gone.start)
            if gone.mined {
                // Bottom rows leave first, as if the block drops out underneath.
                let delay = Double(gone.tile.row) / Double(state.side) * 0.3
                let t = easeIn((age - delay) / (LiveMempoolModel.Timing.sink - 0.3))
                if !reduceMotion { r = r.offsetBy(dx: 0, dy: t * size.height * 0.4) }
                add(r, opacity: base * (1 - t))
            } else {
                let t = min(max(age / LiveMempoolModel.Timing.fade, 0), 1)
                if !reduceMotion { r = r.insetBy(dx: r.width * 0.25 * t, dy: r.height * 0.25 * t) }
                add(r, opacity: base * (1 - t))
            }
        }

        for step in 1...steps where !paths[step].isEmpty {
            context.fill(paths[step], with: .color(Color.bitcoinOrange.opacity(Double(step) / Double(steps))))
        }
    }

    private func easeOut(_ t: Double) -> Double {
        let c = min(max(t, 0), 1)
        return 1 - (1 - c) * (1 - c) * (1 - c)
    }

    private func easeIn(_ t: Double) -> Double {
        let c = min(max(t, 0), 1)
        return c * c
    }
}

// MARK: - Formatting

enum MempoolFeeFormat {
    /// Fee rate in sat/vB: one decimal below 10 (sub-1 sat/vB rates are common
    /// now), whole numbers above.
    static func rate(_ value: Double) -> String {
        value < 10
            ? Formatters.formatDecimal(value, fractionDigits: 1)
            : Formatters.formatAmount(Int(value.rounded()))
    }
}
