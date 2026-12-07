//
//  WalletViewModel.swift
//  BitcoinWidgets
//
//  View state of the Wallet tab: the wallet list, totals in sats and fiat, and the
//  user actions (add, rename, remove, reorder, refresh, rescan). Network sync
//  lives in WalletSyncEngine, key checks in WalletKeyValidator.
//

import Foundation
import Combine
import UIKit

enum WalletError: LocalizedError {
    case duplicate
    var errorDescription: String? {
        switch self {
        case .duplicate: return String(localized: "This wallet has already been added.")
        }
    }
}

@MainActor
final class WalletViewModel: ObservableObject {

    @Published var wallets: [Wallet] = []
    @Published private(set) var totalBalanceSats: Int = 0
    @Published private(set) var totalBalanceFiat: Double = 0
    /// Mirrors the sync engine's last error; setting it to nil dismisses it.
    @Published var errorMessage: String? {
        didSet { if errorMessage == nil, engine.errorMessage != nil { engine.errorMessage = nil } }
    }

    private let store: WalletManager
    private let engine: WalletSyncEngine

    init(
        store: WalletManager? = nil,
        engine: WalletSyncEngine? = nil,
        network: NetworkStatsStore? = nil,
        settings: SettingsManager? = nil
    ) {
        let store = store ?? .shared
        let engine = engine ?? .shared
        let network = network ?? .shared
        let settings = settings ?? .shared
        self.store = store
        self.engine = engine

        wallets = store.wallets
        store.$wallets
            .receive(on: DispatchQueue.main)
            .assign(to: &$wallets)

        // Totals are derived from the store's emitted value (not `wallets`, which
        // arrives a run-loop later), so every sync save updates them at once.
        store.$wallets
            .map { $0.reduce(0) { $0 + $1.totalBalanceSats } }
            .removeDuplicates()
            .assign(to: &$totalBalanceSats)

        // @Published emits before the property changes, so the price is computed
        // from the emitted dictionary rather than read back from the store.
        $totalBalanceSats
            .combineLatest(network.$prices, settings.$preferredCurrency)
            .map { sats, prices, currency in
                let price = (prices[currency.uppercased()] ?? 0) * NetworkStatsStore.priceDisplayMultiplier
                return Double(sats) / Double(BitcoinConsensus.satsPerBTC) * price
            }
            .assign(to: &$totalBalanceFiat)

        engine.$errorMessage
            .removeDuplicates()
            .assign(to: &$errorMessage)

        engine.resumePendingSyncs()
    }

    // MARK: - Key checks (forwarded for the Add Wallet form)

    func detectWalletType(_ key: String) -> WalletType { WalletKeyValidator.walletType(for: key) }
    func isValidInput(_ key: String) -> Bool { WalletKeyValidator.isValidInput(key) }
    func isPrivateKey(_ key: String) -> Bool { WalletKeyValidator.isPrivateKey(key) }

    // MARK: - Add / remove / rename / order

    /// Validates locally (no network), saves the wallet at once and queues its
    /// first scan. Throws on an invalid key or a duplicate.
    func addWallet(name: String, publicKey: String) async throws {
        let key = publicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let type = WalletKeyValidator.walletType(for: key)
        errorMessage = nil

        if store.wallets.contains(where: { $0.publicKey == key }) {
            throw WalletError.duplicate
        }
        // Deriving the first address catches bad extended keys in milliseconds.
        if type.isHDWallet {
            _ = try AddressDeriver.deriveAddress(from: key, chain: 0, index: 0, type: type)
        }

        let wallet = Wallet(
            id: UUID(),
            name: name,
            publicKey: key,
            type: type,
            colorHex: Wallet.neutralColorHex,
            addresses: [],
            transactions: [],
            lastScanned: nil,
            isSyncing: true
        )
        store.addWallet(wallet)
        engine.startInitialSync(of: wallet.id)
    }

    func removeWallet(_ wallet: Wallet) {
        store.removeWallet(wallet)
    }

    func renameWallet(_ wallet: Wallet, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.update(id: wallet.id) { $0.name = trimmed }
    }

    func moveWallet(from source: IndexSet, to destination: Int) {
        store.moveWallet(from: source, to: destination)
    }

    // MARK: - Sync

    /// Pull-to-refresh: returns at once so the indicator disappears; the sync runs
    /// in the engine, independent of the view's refresh task.
    func refreshAll() async {
        Haptics.trigger(.medium)
        engine.refreshAll()
    }

    /// Detail-view pull-to-refresh, fire-and-forget like `refreshAll()`.
    func refreshSingle(_ wallet: Wallet) async {
        Haptics.trigger(.light)
        engine.refreshOne(wallet.id)
    }

    /// Complete gap-limit rescan from index 0.
    func rescanWallet(_ wallet: Wallet) {
        if engine.rescan(wallet.id) { Haptics.trigger(.medium) }
    }
}
