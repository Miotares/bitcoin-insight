//
//  TransactionMerger.swift
//  BitcoinWidgets
//
//  Folds freshly fetched per-address histories into a wallet's stored tx list.
//  Pure functions on value types, so the merge rules can be unit-tested without
//  any networking.
//

import Foundation

nonisolated enum TransactionMerger {

    /// Folds per-address `histories` into `transactions` (by txid, summing each
    /// address's share, see `WalletTransaction.merging`). For every address in
    /// `histories`, an unconfirmed tx it no longer reports (RBF-replaced or dropped
    /// from the mempool) loses that address's share and disappears once no share
    /// is left, so phantom "pending" txs don't stay forever.
    static func apply(
        _ histories: [String: [WalletTransaction]],
        to transactions: [WalletTransaction]
    ) -> [WalletTransaction] {
        var list = transactions
        for (address, fresh) in histories {
            merge(fresh, into: &list)
            let freshIDs = Set(fresh.map(\.txid))
            for i in list.indices where !list[i].confirmed && !freshIDs.contains(list[i].txid) {
                guard var deltas = list[i].addressDeltas, deltas[address] != nil else { continue }
                deltas[address] = nil
                list[i].addressDeltas = deltas
                list[i].valueSats = deltas.values.reduce(0, +)
            }
        }
        return list.filter { $0.addressDeltas?.isEmpty != true }
    }

    /// Merges `incoming` into `existing` by txid without pruning anything.
    static func merge(_ incoming: [WalletTransaction], into existing: inout [WalletTransaction]) {
        var position: [String: Int] = [:]
        for (i, tx) in existing.enumerated() { position[tx.txid] = i }
        for tx in incoming {
            if let i = position[tx.txid] {
                existing[i] = existing[i].merging(tx)
            } else {
                position[tx.txid] = existing.count
                existing.append(tx)
            }
        }
    }

    /// Union of several chains' histories; a later entry for the same address wins.
    static func combined(_ histories: [[String: [WalletTransaction]]]) -> [String: [WalletTransaction]] {
        histories.reduce(into: [:]) { $0.merge($1) { _, new in new } }
    }
}
