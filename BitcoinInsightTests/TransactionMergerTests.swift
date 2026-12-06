//
//  TransactionMergerTests.swift
//  BitcoinInsightTests
//

import Foundation
import Testing
@testable import BitcoinWidgets

struct TransactionMergerTests {

    private func tx(_ id: String, _ deltas: [String: Int], confirmed: Bool = true, time: Int? = 1) -> WalletTransaction {
        WalletTransaction(
            txid: id, confirmed: confirmed, blockTime: confirmed ? time : nil,
            valueSats: deltas.values.reduce(0, +), fee: nil,
            sourceAddress: deltas.keys.first ?? "", addressDeltas: deltas)
    }

    @Test func sumsSharesOfOneTxAcrossAddresses() {
        // Spend from A with change back to B: each history sees only its own share.
        let merged = TransactionMerger.apply(
            ["A": [tx("t1", ["A": -10_000])], "B": [tx("t1", ["B": 7_000])]],
            to: [])
        #expect(merged.count == 1)
        #expect(merged[0].valueSats == -3_000)
        #expect(merged[0].addressDeltas == ["A": -10_000, "B": 7_000])
    }

    @Test func dropsPendingTxNoLongerReported() {
        let stored = [tx("pending", ["A": 5_000], confirmed: false), tx("old", ["A": 1_000])]
        // A's fresh history no longer has the pending tx (replaced / dropped).
        let merged = TransactionMerger.apply(["A": [tx("old", ["A": 1_000])]], to: stored)
        #expect(merged.map(\.txid) == ["old"])
    }

    @Test func keepsPendingShareOfOtherAddresses() {
        let stored = [tx("p", ["A": 5_000, "B": 2_000], confirmed: false)]
        let merged = TransactionMerger.apply(["A": []], to: stored)
        #expect(merged.count == 1)
        #expect(merged[0].addressDeltas == ["B": 2_000])
        #expect(merged[0].valueSats == 2_000)
    }

    @Test func confirmationComesFromNewerView() {
        var list = [tx("t", ["A": 1], confirmed: false)]
        TransactionMerger.merge([tx("t", ["A": 1], confirmed: true, time: 42)], into: &list)
        #expect(list.count == 1)
        #expect(list[0].confirmed)
        #expect(list[0].blockTime == 42)
    }

    @Test func sortedTransactionsPutsPendingFirst() {
        let wallet = Wallet(
            id: .init(), name: "w", publicKey: "x", type: .singleAddress,
            colorHex: Wallet.neutralColorHex, addresses: [],
            transactions: [tx("a", ["A": 1], time: 10), tx("p1", ["A": 1], confirmed: false),
                           tx("b", ["A": 1], time: 20), tx("p2", ["A": 1], confirmed: false)],
            lastScanned: nil)
        let order = wallet.sortedTransactions.map(\.txid)
        #expect(Set(order.prefix(2)) == ["p1", "p2"])
        #expect(Array(order.suffix(2)) == ["b", "a"])
    }
}
