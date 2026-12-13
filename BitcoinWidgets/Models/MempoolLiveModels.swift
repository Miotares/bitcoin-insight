//
//  MempoolLiveModels.swift
//  BitcoinWidgets
//
//  Websocket payloads for the live mempool view in the Explore tab
//  (`track-mempool-block`). mempool.space sends the transactions of one
//  projected block once as a snapshot, then only the changes. Transactions come
//  as compact arrays: [txid, fee, vsize, value, rate, flags, time, ...]. That
//  layout is not documented, so decoding reads only the leading fields it needs
//  and ignores the rest.
//

import Foundation

/// One transaction in a projected block.
nonisolated struct ProjectedTx: Decodable, Equatable, Sendable {
    let txid: String
    /// Fee in sats.
    let fee: Int
    /// Virtual size in vBytes.
    let vsize: Double
    /// Fee rate in sat/vB.
    var rate: Double

    init(txid: String, fee: Int, vsize: Double, rate: Double) {
        self.txid = txid
        self.fee = fee
        self.vsize = vsize
        self.rate = rate
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        txid = try c.decode(String.self)
        fee = Int(try c.decode(Double.self))
        vsize = try c.decode(Double.self)
        _ = try c.decode(Double.self) // output value, unused
        rate = try c.decode(Double.self)
    }
}

/// A fee-rate change of a transaction already in the block (e.g. through CPFP):
/// [txid, rate, flags, ...].
nonisolated struct ProjectedTxChange: Decodable, Equatable, Sendable {
    let txid: String
    let rate: Double

    init(txid: String, rate: Double) {
        self.txid = txid
        self.rate = rate
    }

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        txid = try c.decode(String.self)
        rate = try c.decode(Double.self)
    }
}

nonisolated struct ProjectedTxDelta: Decodable, Equatable, Sendable {
    var added: [ProjectedTx] = []
    var removed: [String] = []
    var changed: [ProjectedTxChange] = []

    init(added: [ProjectedTx] = [], removed: [String] = [], changed: [ProjectedTxChange] = []) {
        self.added = added
        self.removed = removed
        self.changed = changed
    }

    private enum Keys: String, CodingKey { case added, removed, changed }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        added = try c.decodeIfPresent([ProjectedTx].self, forKey: .added) ?? []
        removed = try c.decodeIfPresent([String].self, forKey: .removed) ?? []
        changed = try c.decodeIfPresent([ProjectedTxChange].self, forKey: .changed) ?? []
    }
}

/// `projected-block-transactions`: either the full snapshot or a delta.
nonisolated struct ProjectedBlockTransactions: Decodable, Sendable {
    let index: Int
    let blockTransactions: [ProjectedTx]?
    let delta: ProjectedTxDelta?
}
