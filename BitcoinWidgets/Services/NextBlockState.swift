//
//  NextBlockState.swift
//  BitcoinWidgets
//
//  The transactions of one projected block, packed into a square grid of tiles
//  for the live mempool view. Pure value type, no UI, so it is unit-testable.
//
//  Packing: each transaction is a square tile whose area follows its vsize.
//  A snapshot is laid out by fee rate, highest first, filling the block from
//  the bottom row up, so the cheapest transactions sit at the top edge where
//  the block is contested. Deltas keep every existing tile in place: removed
//  tiles free their cells and new ones drop into the first free spot. That
//  keeps the picture calm between blocks; the next snapshot re-sorts it.
//

import Foundation

nonisolated struct NextBlockState: Sendable {

    /// A tile on the grid. `row` 0 is the bottom row.
    struct Tile: Equatable, Sendable {
        let col: Int
        let row: Int
        let size: Int
    }

    /// Cells per edge of the square grid.
    let side: Int
    /// vBytes one cell stands for, so a full block (1 MvB) fills the grid.
    let cellVBytes: Double

    private(set) var txs: [String: ProjectedTx] = [:]
    private(set) var tiles: [String: Tile] = [:]

    private var occupied: [Bool]
    private var freeInRow: [Int]
    private var lowestOpenRow = 0

    init(side: Int = 64, capacityVBytes: Double = 1_000_000) {
        self.side = side
        self.cellVBytes = capacityVBytes / Double(side * side)
        occupied = Array(repeating: false, count: side * side)
        freeInRow = Array(repeating: side, count: side)
    }

    var count: Int { txs.count }

    /// Edge length in cells for a transaction of `vsize` vBytes (at least 1,
    /// capped so a single huge transaction can't swallow the block).
    func tileSize(forVSize vsize: Double) -> Int {
        let edge = Int((max(vsize, 1) / cellVBytes).squareRoot().rounded(.up))
        return min(max(edge, 1), max(side / 4, 1))
    }

    // MARK: - Snapshot

    /// Replaces everything with a fresh snapshot. Returns the txids that got a tile.
    @discardableResult
    mutating func load(_ snapshot: [ProjectedTx]) -> [String] {
        txs = Dictionary(snapshot.map { ($0.txid, $0) }, uniquingKeysWith: { _, new in new })
        tiles = [:]
        occupied = Array(repeating: false, count: side * side)
        freeInRow = Array(repeating: side, count: side)
        lowestOpenRow = 0

        var placed: [String] = []
        let ordered = txs.values.sorted {
            $0.rate != $1.rate ? $0.rate > $1.rate : $0.txid < $1.txid
        }
        for tx in ordered where place(tx) {
            placed.append(tx.txid)
        }
        return placed
    }

    // MARK: - Delta

    struct DeltaResult: Sendable {
        /// New transactions that got a tile.
        var placed: [String] = []
        /// Tiles that left, with the fee rate they had (for the fade-out).
        var removed: [(tile: Tile, rate: Double)] = []
    }

    /// Applies a delta. Unknown removals and duplicate additions are ignored, so
    /// a missed frame degrades the picture slightly instead of breaking it.
    mutating func apply(_ delta: ProjectedTxDelta) -> DeltaResult {
        var result = DeltaResult()
        for txid in delta.removed {
            guard let tx = txs.removeValue(forKey: txid) else { continue }
            if let tile = tiles.removeValue(forKey: txid) {
                setCells(of: tile, occupied: false)
                result.removed.append((tile, tx.rate))
            }
        }
        for change in delta.changed {
            txs[change.txid]?.rate = change.rate
        }
        // Higher fee rates claim the free space first.
        for tx in delta.added.sorted(by: { $0.rate > $1.rate }) where txs[tx.txid] == nil {
            txs[tx.txid] = tx
            if place(tx) { result.placed.append(tx.txid) }
        }
        return result
    }

    /// The transaction whose tile covers a cell, for tap handling.
    func txid(atCol col: Int, row: Int) -> String? {
        tiles.first { _, t in
            col >= t.col && col < t.col + t.size && row >= t.row && row < t.row + t.size
        }?.key
    }

    // MARK: - Packing

    private mutating func place(_ tx: ProjectedTx) -> Bool {
        let size = tileSize(forVSize: tx.vsize)
        guard let spot = firstFit(size: size) else { return false }
        let tile = Tile(col: spot.col, row: spot.row, size: size)
        tiles[tx.txid] = tile
        setCells(of: tile, occupied: true)
        return true
    }

    /// First free square of `size`, scanning rows bottom-up and columns left to right.
    private func firstFit(size: Int) -> (col: Int, row: Int)? {
        guard size <= side, lowestOpenRow <= side - size else { return nil }
        for row in lowestOpenRow...(side - size) where freeInRow[row] >= size {
            var col = 0
            while col <= side - size {
                if let blocked = firstBlockedColumn(col: col, row: row, size: size) {
                    col = blocked + 1
                } else {
                    return (col, row)
                }
            }
        }
        return nil
    }

    /// Rightmost occupied column inside the square, or nil when it is all free.
    private func firstBlockedColumn(col: Int, row: Int, size: Int) -> Int? {
        var blocked: Int?
        for r in row..<(row + size) {
            for c in col..<(col + size) where occupied[r * side + c] {
                blocked = max(blocked ?? c, c)
            }
        }
        return blocked
    }

    private mutating func setCells(of tile: Tile, occupied value: Bool) {
        for r in tile.row..<(tile.row + tile.size) {
            for c in tile.col..<(tile.col + tile.size) {
                occupied[r * side + c] = value
            }
            freeInRow[r] += value ? -tile.size : tile.size
        }
        if value {
            while lowestOpenRow < side, freeInRow[lowestOpenRow] == 0 { lowestOpenRow += 1 }
        } else {
            lowestOpenRow = min(lowestOpenRow, tile.row)
        }
    }
}
