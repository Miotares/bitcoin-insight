//
//  NextBlockStateTests.swift
//  BitcoinInsightTests
//
//  Packing and delta handling of the live mempool grid, and decoding of the
//  compact websocket transaction arrays.
//

import Foundation
import Testing
@testable import BitcoinWidgets

struct NextBlockStateTests {

    private func tx(_ id: String, vsize: Double = 140, rate: Double = 2) -> ProjectedTx {
        ProjectedTx(txid: id, fee: Int(vsize * rate), vsize: vsize, rate: rate)
    }

    /// Every covered cell belongs to exactly one tile, and all tiles stay on the grid.
    private func assertNoOverlap(_ state: NextBlockState) {
        var seen = Set<Int>()
        for tile in state.tiles.values {
            #expect(tile.col >= 0 && tile.row >= 0)
            #expect(tile.col + tile.size <= state.side && tile.row + tile.size <= state.side)
            for r in tile.row..<(tile.row + tile.size) {
                for c in tile.col..<(tile.col + tile.size) {
                    #expect(seen.insert(r * state.side + c).inserted)
                }
            }
        }
    }

    @Test func tileSizeFollowsVSize() {
        let state = NextBlockState(side: 64)
        #expect(state.tileSize(forVSize: 1) == 1)
        #expect(state.tileSize(forVSize: state.cellVBytes) == 1)
        #expect(state.tileSize(forVSize: state.cellVBytes * 4) == 2)
        #expect(state.tileSize(forVSize: state.cellVBytes * 4.1) == 3)
        // Capped at a quarter of the edge.
        #expect(state.tileSize(forVSize: 400_000) == 16)
    }

    @Test func snapshotFillsBottomUpByFeeRate() {
        var state = NextBlockState(side: 8, capacityVBytes: 64)
        let placed = state.load([tx("cheap", vsize: 1, rate: 1), tx("rich", vsize: 1, rate: 50), tx("mid", vsize: 1, rate: 5)])
        #expect(placed == ["rich", "mid", "cheap"])
        #expect(state.tiles["rich"] == .init(col: 0, row: 0, size: 1))
        #expect(state.tiles["mid"] == .init(col: 1, row: 0, size: 1))
        #expect(state.tiles["cheap"] == .init(col: 2, row: 0, size: 1))
    }

    @Test func mixedSizesNeverOverlap() {
        var state = NextBlockState(side: 32, capacityVBytes: 1_000_000)
        let txs = (0..<400).map { i in
            tx("t\(i)", vsize: Double([140, 250, 900, 4_000, 20_000][i % 5]), rate: Double(i % 37) + 1)
        }
        state.load(txs)
        #expect(state.count == 400)
        #expect(!state.tiles.isEmpty)
        assertNoOverlap(state)
    }

    @Test func overflowKeepsTxButGivesNoTile() {
        var state = NextBlockState(side: 2, capacityVBytes: 4)
        let placed = state.load((0..<6).map { tx("t\($0)", vsize: 1, rate: Double(10 - $0)) })
        #expect(placed.count == 4)
        #expect(state.count == 6)
        #expect(state.tiles["t5"] == nil)
    }

    @Test func deltaFreesCellsAndPlacesNewTxInTheGap() {
        var state = NextBlockState(side: 4, capacityVBytes: 16)
        state.load((0..<16).map { tx("t\($0)", vsize: 1, rate: Double(100 - $0)) })
        let freed = state.tiles["t5"]
        let result = state.apply(ProjectedTxDelta(added: [tx("new", vsize: 1, rate: 3)], removed: ["t5"]))

        #expect(result.removed.count == 1)
        #expect(result.removed.first?.tile == freed)
        #expect(result.placed == ["new"])
        #expect(state.tiles["new"] == freed)
        #expect(state.txs["t5"] == nil)
        assertNoOverlap(state)
    }

    @Test func deltaIgnoresUnknownRemovalsAndDuplicates() {
        var state = NextBlockState(side: 4, capacityVBytes: 16)
        state.load([tx("a"), tx("b")])
        let before = state.tiles
        let result = state.apply(ProjectedTxDelta(added: [tx("a", rate: 99)], removed: ["nope"]))
        #expect(result.placed.isEmpty && result.removed.isEmpty)
        #expect(state.tiles == before)
        #expect(state.txs["a"]?.rate == 2)
    }

    @Test func deltaUpdatesChangedRates() {
        var state = NextBlockState()
        state.load([tx("a", rate: 1)])
        _ = state.apply(ProjectedTxDelta(changed: [ProjectedTxChange(txid: "a", rate: 7.5)]))
        #expect(state.txs["a"]?.rate == 7.5)
    }

    @Test func hitTestFindsTheCoveringTile() {
        var state = NextBlockState(side: 8, capacityVBytes: 64)
        state.load([tx("big", vsize: 4, rate: 9), tx("small", vsize: 1, rate: 1)])
        #expect(state.tiles["big"]?.size == 2)
        #expect(state.txid(atCol: 1, row: 1) == "big")
        #expect(state.txid(atCol: 2, row: 0) == "small")
        #expect(state.txid(atCol: 7, row: 7) == nil)
    }

    @Test func decodesCompactWebsocketArrays() throws {
        let json = #"""
        {"index":0,"sequence":109846,"delta":{
          "added":[["8f65d1a7",347,109.25,6384451,2.16,1099511762953,1796640030]],
          "removed":["e5adbb31"],
          "changed":[["a4032560",2.16,1099511697417,0]]}}
        """#
        let frame = try JSONDecoder().decode(ProjectedBlockTransactions.self, from: Data(json.utf8))
        #expect(frame.index == 0)
        #expect(frame.blockTransactions == nil)
        #expect(frame.delta?.added == [ProjectedTx(txid: "8f65d1a7", fee: 347, vsize: 109.25, rate: 2.16)])
        #expect(frame.delta?.removed == ["e5adbb31"])
        #expect(frame.delta?.changed == [ProjectedTxChange(txid: "a4032560", rate: 2.16)])
    }

    @Test func decodesSnapshot() throws {
        let json = #"{"index":1,"sequence":5,"blockTransactions":[["aa",35800,177.5,33665153,201.69,1,2]]}"#
        let frame = try JSONDecoder().decode(ProjectedBlockTransactions.self, from: Data(json.utf8))
        #expect(frame.index == 1)
        #expect(frame.blockTransactions?.first?.rate == 201.69)
        #expect(frame.delta == nil)
    }
}
