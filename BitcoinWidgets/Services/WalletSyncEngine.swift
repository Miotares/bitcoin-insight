//
//  WalletSyncEngine.swift
//  BitcoinWidgets
//
//  Everything that talks to the network on behalf of the watch-only wallets:
//  the first gap-limit scan (resumable), incremental refreshes, single-address
//  history sync, the serial first-scan queue and the refresh on a new block.
//
//  It is a process-wide singleton on purpose. The Wallet tab's view model is torn
//  down and rebuilt on lock/unlock; a scan started by the old one keeps running
//  here, and the new one sees the same in-flight set instead of starting a second,
//  competing scan of the same wallet. All results are written to WalletManager,
//  which every view observes.
//
//  Privacy: addresses and xpub-derived data only ever go to mempool.space (with
//  Blockstream as fallback) through WalletAPIService. Nothing runs in the
//  background: new-block refreshes are driven by NetworkStatsStore, which only
//  polls while the app is in the foreground.
//

import Foundation
import Combine

@MainActor
final class WalletSyncEngine: ObservableObject {
    static let shared = WalletSyncEngine()

    /// User-facing message for the last failed sync (cancellations excluded).
    @Published var errorMessage: String?

    private let store: WalletManager
    private let settings: SettingsManager

    /// Task-group window for parallel lookups. The process-wide RequestGate in
    /// WalletAPIService decides how many requests are actually in flight, so this
    /// only needs to be large enough to keep it fed.
    private let maxConcurrentRequests = 8
    /// Automatic refreshes re-check the long tail of emptied addresses at most this often.
    private let fullSweepInterval: TimeInterval = 30 * 60
    /// A new block doesn't re-refresh a wallet that finished a sync this recently.
    private let newBlockDebounce: TimeInterval = 45

    /// Wallet IDs with a sync in flight.
    private var activeSyncs = Set<UUID>()
    /// When each wallet last re-checked ALL of its used addresses.
    private var lastFullSweep: [UUID: Date] = [:]
    /// Serial first-scan queue: prevents several first scans from hammering the API at once.
    private var syncQueue: [UUID] = []
    private var isSyncQueueRunning = false

    private var lastSeenBlockHeight = 0
    private var isAutoRefreshing = false
    private var cancellables = Set<AnyCancellable>()

    private var gapLimit: Int { settings.gapLimit }

    init(
        store: WalletManager? = nil,
        settings: SettingsManager? = nil,
        network: NetworkStatsStore? = nil
    ) {
        let store = store ?? .shared
        let settings = settings ?? .shared
        let network = network ?? .shared
        self.store = store
        self.settings = settings

        // Seed from the current tip so the first block edge after launch counts.
        lastSeenBlockHeight = network.blockHeight
        network.$blockHeight
            .sink { [weak self] height in self?.handleBlockHeight(height) }
            .store(in: &cancellables)
    }

    // MARK: - Public entry points

    /// Queues the first scan of a wallet that was just added.
    func startInitialSync(of walletID: UUID) {
        enqueueSync(walletID)
    }

    /// Forces a complete gap-limit rescan from index 0 (e.g. after changing the
    /// gap limit). Clears derived state and re-runs the first scan via the queue;
    /// the sync banner then shows the first-scan copy because `addresses` is empty.
    /// Returns false when the wallet is busy syncing and nothing was started.
    @discardableResult
    func rescan(_ walletID: UUID) -> Bool {
        guard let live = store.wallet(id: walletID),
              !live.isSyncing, !activeSyncs.contains(walletID) else { return false }
        store.update(id: walletID) {
            $0.addresses = []
            $0.transactions = []
            $0.lastScanned = nil
            $0.isSyncing = true
        }
        enqueueSync(walletID)
        return true
    }

    /// Refreshes every wallet in parallel (the shared RequestGate bounds the total
    /// rate). Runs in an unstructured task so a pull-to-refresh can return at once
    /// without its view-scoped task cancelling the URLSession calls.
    func refreshAll() {
        let ids = store.wallets.map(\.id)
        Task { await self.refreshEach(ids, fullSweep: { _ in true }) }
    }

    /// Fire-and-forget refresh of one wallet (detail-view pull-to-refresh).
    func refreshOne(_ walletID: UUID) {
        Task { await self.refresh(walletID, fullSweep: true) }
    }

    // MARK: - Queue

    /// Restarts wallets that never completed their first scan (app was closed
    /// mid-scan, or the scan failed). Runs on launch and whenever the Wallet tab
    /// is rebuilt; wallets already queued or in flight are skipped.
    func resumePendingSyncs() {
        for wallet in store.wallets where wallet.lastScanned == nil
            && !activeSyncs.contains(wallet.id) && !syncQueue.contains(wallet.id) {
            store.update(id: wallet.id) { $0.isSyncing = true }
            enqueueSync(wallet.id)
        }
    }

    private func enqueueSync(_ walletID: UUID) {
        guard !syncQueue.contains(walletID) else { return }
        syncQueue.append(walletID)
        guard !isSyncQueueRunning else { return }
        isSyncQueueRunning = true
        Task {
            while !self.syncQueue.isEmpty {
                await self.initialSync(self.syncQueue.removeFirst())
            }
            self.isSyncQueueRunning = false
        }
    }

    // MARK: - New block

    /// Reacts to the tip height advancing; ignores the 0 → N launch baseline.
    private func handleBlockHeight(_ height: Int) {
        guard height > 0 else { return }
        let previous = lastSeenBlockHeight
        lastSeenBlockHeight = height
        guard previous > 0, height > previous else { return }
        refreshOnNewBlock()
    }

    /// Lightweight incremental refresh of each idle, already-scanned wallet that
    /// wasn't refreshed in the last 45 s. Skipped entirely while the Wallet tab is
    /// turned off.
    private func refreshOnNewBlock() {
        guard settings.showWalletTab, !isAutoRefreshing else { return }
        let now = Date()
        let due = store.wallets.filter { wallet in
            guard !wallet.isSyncing, let scanned = wallet.lastScanned else { return false }
            return now.timeIntervalSince(scanned) > newBlockDebounce
        }
        guard !due.isEmpty else { return }

        isAutoRefreshing = true
        Task {
            await self.refreshEach(due.map(\.id)) { id in
                now.timeIntervalSince(self.lastFullSweep[id] ?? .distantPast) > self.fullSweepInterval
            }
            self.isAutoRefreshing = false
        }
    }

    // MARK: - Sync runs

    private func refreshEach(_ ids: [UUID], fullSweep: (UUID) -> Bool) async {
        await withTaskGroup(of: Void.self) { group in
            for id in ids {
                let sweep = fullSweep(id)
                group.addTask { await self.refresh(id, fullSweep: sweep) }
            }
        }
    }

    /// Refresh of an already-known wallet. `fullSweep: false` (automatic new-block
    /// refresh) skips re-checking emptied, inactive addresses.
    private func refresh(_ walletID: UUID, fullSweep: Bool) async {
        guard let live = store.wallet(id: walletID), !live.isSyncing else { return }
        errorMessage = nil
        await run(walletID) {
            if live.type.isHDWallet {
                // Incremental if we already have data; full scan if first time.
                return live.addresses.isEmpty
                    ? try await self.scanHDWallet(live)
                    : try await self.incrementalRefreshHDWallet(live, fullSweep: fullSweep)
            }
            return try await self.syncSingleAddress(live)
        }
    }

    /// First scan (or resumed / forced rescan) of a wallet that never completed one.
    /// HD scans continue after the last saved address per chain; single-address
    /// syncs continue paging from the oldest confirmed tx already saved.
    private func initialSync(_ walletID: UUID) async {
        guard let wallet = store.wallet(id: walletID), wallet.lastScanned == nil else { return }
        await run(walletID) {
            wallet.type.isHDWallet
                ? try await self.scanHDWallet(wallet)
                : try await self.syncSingleAddress(wallet)
        }
    }

    /// Shared bookkeeping of every sync run: the in-flight guard, the syncing flag,
    /// and saving the result. On failure the stored state is kept as is, including
    /// any partial progress saved during the run, and only the flag is cleared.
    private func run(_ walletID: UUID, _ sync: () async throws -> Wallet) async {
        guard activeSyncs.insert(walletID).inserted else { return }
        defer { activeSyncs.remove(walletID) }
        store.update(id: walletID) { $0.isSyncing = true }

        do {
            let result = try await sync()
            store.update(id: walletID) {
                $0.addresses = result.addresses
                $0.transactions = result.transactions
                $0.lastScanned = Date()
                $0.isSyncing = false
            }
        } catch {
            store.update(id: walletID) { $0.isSyncing = false }
            if !Self.isCancellation(error) { errorMessage = Self.friendlyMessage(for: error) }
        }
    }

    /// Persists in-progress results (resume checkpoint, early balance update).
    private func savePartial(_ walletID: UUID, addresses: [WalletAddress], transactions: [WalletTransaction]) {
        store.update(id: walletID) {
            $0.addresses = addresses
            $0.transactions = transactions
            $0.isSyncing = true
        }
    }

    // MARK: - Batched gap-limit chain scan

    /// Newly found used addresses of one chain plus their full histories.
    private struct ChainScanResult {
        var addresses: [WalletAddress] = []
        var histories: [String: [WalletTransaction]] = [:]
    }

    /// Latest per-chain results of a running first scan, so the two concurrently
    /// scanned chains can save their combined progress.
    private final class ScanProgress {
        let base: Wallet
        var chains: [Int: ChainScanResult] = [:]
        init(base: Wallet) { self.base = base }

        var found: [ChainScanResult] { [0, 1].compactMap { chains[$0] } }
    }

    /// Scans one chain (0 = external, 1 = change) for used addresses from
    /// `startIndex` in bounded-parallel batches.
    ///
    /// Each batch probes exactly the number of addresses still needed to close the
    /// gap (`gapLimit - consecutiveEmpty`) in parallel and evaluates the results
    /// in index order, so the gap logic is identical to a serial scan. Histories of
    /// all hits in a batch are fetched in parallel too. With `progress`, the wallet
    /// is saved after every batch with a hit, so an interrupted scan resumes there.
    private func scanChain(
        _ wallet: Wallet,
        chain: Int,
        startIndex: Int,
        progress: ScanProgress? = nil
    ) async throws -> ChainScanResult {
        var result = ChainScanResult()
        var consecutiveEmpty = 0
        var index = startIndex

        while consecutiveEmpty < gapLimit {
            let batchSize = gapLimit - consecutiveEmpty
            let derived: [(index: Int, address: String)] = try (index..<index + batchSize).map {
                (index: $0, address: try AddressDeriver.deriveAddress(
                    from: wallet.publicKey, chain: chain, index: $0, type: wallet.type))
            }

            let infos = try await WalletAPIService.fetchAddressDataConcurrently(
                derived.map(\.address), maxConcurrent: maxConcurrentRequests
            )

            var hits: [(index: Int, address: String, info: AddressAPIResponse)] = []
            for item in derived {
                guard let info = infos[item.address] else { continue }
                if info.txCount == 0 {
                    consecutiveEmpty += 1
                    if consecutiveEmpty >= gapLimit { break }   // gap closed, ignore rest of batch
                } else {
                    consecutiveEmpty = 0
                    hits.append((item.index, item.address, info))
                }
            }

            if !hits.isEmpty {
                let histories = try await WalletAPIService.fetchHistoriesConcurrently(
                    hits.map { ($0.address, $0.info.confirmedTxCount) },
                    maxConcurrent: maxConcurrentRequests
                )
                for hit in hits {
                    result.addresses.append(WalletAddress(
                        id: UUID(), address: hit.address,
                        derivationIndex: hit.index, chain: chain,
                        balanceSats: hit.info.balanceSats, txCount: hit.info.txCount,
                        mempoolTxCount: hit.info.mempoolTxCount
                    ))
                    result.histories[hit.address] = histories[hit.address] ?? []
                }
                if let progress {
                    progress.chains[chain] = result
                    let merged = Self.merging(progress.found, into: progress.base)
                    savePartial(progress.base.id, addresses: merged.addresses, transactions: merged.transactions)
                }
            }

            index += batchSize
        }
        return result
    }

    /// `wallet` with the chains' new addresses appended and their histories folded in.
    private static func merging(_ chains: [ChainScanResult], into wallet: Wallet) -> Wallet {
        var updated = wallet
        updated.addresses = wallet.addresses + chains.flatMap(\.addresses)
        updated.transactions = TransactionMerger.apply(
            TransactionMerger.combined(chains.map(\.histories)), to: wallet.transactions)
        return updated
    }

    private func nextIndex(_ wallet: Wallet, chain: Int) -> Int {
        (wallet.addresses.filter { $0.chain == chain }.compactMap(\.derivationIndex).max() ?? -1) + 1
    }

    // MARK: - Full HD wallet scan

    /// Gap-limit scan of both chains, run concurrently, starting after the highest
    /// index already saved per chain: index 0 on a fresh scan, so the same path also
    /// resumes a scan that was interrupted.
    private func scanHDWallet(_ wallet: Wallet) async throws -> Wallet {
        let progress = ScanProgress(base: wallet)
        async let external = scanChain(
            wallet, chain: 0, startIndex: nextIndex(wallet, chain: 0), progress: progress)
        async let change = scanChain(
            wallet, chain: 1, startIndex: nextIndex(wallet, chain: 1), progress: progress)
        return Self.merging(try await [external, change], into: wallet)
    }

    // MARK: - Incremental HD wallet refresh

    /// Re-checks known addresses and returns their fresh stats plus the histories of
    /// those that changed. A history is re-fetched when:
    ///  • the effective (confirmed + mempool) count changed, OR
    ///  • there is pending activity now, OR
    ///  • there WAS pending activity last time: a mempool → confirmed flip leaves the
    ///    effective count identical, so without this the tx would stay "Unconfirmed"
    ///    forever (and a dropped / replaced one would never disappear), OR
    ///  • `refetchAll` (one-time rebuild of legacy tx lists).
    private func recheck(
        _ addresses: [WalletAddress],
        knownConfirmedTxids: Set<String>,
        refetchAll: Bool
    ) async throws -> (addresses: [WalletAddress], histories: [String: [WalletTransaction]]) {
        guard !addresses.isEmpty else { return ([], [:]) }
        let infos = try await WalletAPIService.fetchAddressDataConcurrently(
            addresses.map(\.address), maxConcurrent: maxConcurrentRequests
        )

        var updated = addresses
        var toRefetch: [(address: String, expectedConfirmedCount: Int?)] = []
        for i in updated.indices {
            guard let info = infos[updated[i].address] else { continue }
            let oldEffective = updated[i].txCount
            let oldMempool = updated[i].mempoolTxCount ?? 0
            updated[i].balanceSats = info.balanceSats
            updated[i].txCount = info.txCount
            updated[i].mempoolTxCount = info.mempoolTxCount
            if info.txCount != oldEffective || info.mempoolTxCount > 0 || oldMempool > 0
                || (refetchAll && info.txCount > 0) {
                toRefetch.append((updated[i].address, info.confirmedTxCount))
            }
        }

        let histories = try await WalletAPIService.fetchHistoriesConcurrently(
            toRefetch, knownConfirmedTxids: knownConfirmedTxids, maxConcurrent: maxConcurrentRequests
        )
        return (updated, histories)
    }

    /// Smart refresh in two phases:
    ///
    /// 1. "Hot" addresses (funded, pending, or among the newest few per chain) are
    ///    re-checked concurrently with the gap scan beyond the last known index of
    ///    both chains. The result is saved right away, so the headline balance
    ///    updates before phase 2 runs.
    /// 2. The long tail of emptied, inactive addresses is re-checked only on a full
    ///    sweep (manual refresh, or at most every 30 min automatically), so funds
    ///    landing on a reused old address are still found without paying for
    ///    hundreds of empty-address lookups on every new block.
    ///
    /// Histories are fetched incrementally (pagination stops at the first known
    /// confirmed tx). Tx lists saved before per-address shares existed are rebuilt
    /// once from full histories, which also corrects their net amounts.
    private func incrementalRefreshHDWallet(_ wallet: Wallet, fullSweep: Bool) async throws -> Wallet {
        let rebuild = wallet.transactions.contains { $0.addressDeltas == nil }
        let known: Set<String> = rebuild
            ? []
            : Set(wallet.transactions.lazy.filter(\.confirmed).map(\.txid))

        let newestPerChain: Set<String> = Set([0, 1].flatMap { chain in
            wallet.addresses.filter { $0.chain == chain }
                .sorted { ($0.derivationIndex ?? 0) > ($1.derivationIndex ?? 0) }
                .prefix(5).map(\.address)
        })
        let isHot: (WalletAddress) -> Bool = {
            rebuild || $0.balanceSats != 0 || ($0.mempoolTxCount ?? 0) > 0
                || newestPerChain.contains($0.address)
        }
        let hot = wallet.addresses.filter(isHot)
        let cold = wallet.addresses.filter { !isHot($0) }

        // Phase 1: hot re-check and both frontier scans, all concurrently.
        async let hotResult = recheck(hot, knownConfirmedTxids: known, refetchAll: rebuild)
        async let external = scanChain(wallet, chain: 0, startIndex: nextIndex(wallet, chain: 0))
        async let change = scanChain(wallet, chain: 1, startIndex: nextIndex(wallet, chain: 1))
        let (rechecked, frontier) = try await (hotResult, [external, change])

        var updated = wallet
        updated.addresses = Self.replacing(wallet.addresses, with: rechecked.addresses)
            + frontier.flatMap(\.addresses)
        let histories = TransactionMerger.combined([rechecked.histories] + frontier.map(\.histories))
        updated.transactions = TransactionMerger.apply(histories, to: rebuild ? [] : wallet.transactions)

        if rebuild { lastFullSweep[wallet.id] = Date() }
        guard fullSweep, !rebuild, !cold.isEmpty else { return updated }

        // Show phase-1 results now; the cold sweep below rarely changes anything.
        savePartial(wallet.id, addresses: updated.addresses, transactions: updated.transactions)

        // Phase 2: cold sweep.
        let swept = try await recheck(cold, knownConfirmedTxids: known, refetchAll: false)
        updated.addresses = Self.replacing(updated.addresses, with: swept.addresses)
        updated.transactions = TransactionMerger.apply(swept.histories, to: updated.transactions)
        lastFullSweep[wallet.id] = Date()
        return updated
    }

    /// `addresses` with each entry replaced by its fresh counterpart from `fresh`.
    private static func replacing(_ addresses: [WalletAddress], with fresh: [WalletAddress]) -> [WalletAddress] {
        let byAddress = Dictionary(fresh.map { ($0.address, $0) }, uniquingKeysWith: { _, new in new })
        return addresses.map { byAddress[$0.address] ?? $0 }
    }

    // MARK: - Single address

    /// A wallet that completed a sync before takes the cheap incremental path;
    /// otherwise this is a full (or resumed) initial sync.
    private func syncSingleAddress(_ wallet: Wallet) async throws -> Wallet {
        if wallet.lastScanned != nil, !wallet.transactions.isEmpty {
            return try await refreshSingleAddress(wallet)
        }
        return try await initialSyncSingleAddress(wallet)
    }

    private static func addressEntry(for wallet: Wallet, info: AddressAPIResponse) -> WalletAddress {
        WalletAddress(
            id: wallet.addresses.first?.id ?? UUID(),
            address: wallet.publicKey, derivationIndex: nil, chain: nil,
            balanceSats: info.balanceSats, txCount: info.txCount,
            mempoolTxCount: info.mempoolTxCount
        )
    }

    /// Incremental refresh: only the pages newer than the newest known confirmed tx.
    private func refreshSingleAddress(_ wallet: Wallet) async throws -> Wallet {
        let address = wallet.publicKey
        let info = try await WalletAPIService.fetchAddressData(address: address)

        // Single-address values are already per-address, so legacy entries can be
        // given their share in place (no rebuild needed).
        let stored = wallet.transactions.map { tx -> WalletTransaction in
            var t = tx
            if t.addressDeltas == nil { t.addressDeltas = [address: t.valueSats] }
            return t
        }
        let known = Set(stored.lazy.filter(\.confirmed).map(\.txid))
        let fresh = try await WalletAPIService.fetchFullHistory(
            address: address, expectedConfirmedCount: info.confirmedTxCount, knownConfirmedTxids: known)
        var merged = TransactionMerger.apply([address: fresh], to: stored)

        // Self-heal: if the stored history has a hole (e.g. an older sync stopped
        // short), fetch it in full once instead of staying incomplete forever.
        if merged.lazy.filter(\.confirmed).count < info.confirmedTxCount {
            let full = try await WalletAPIService.fetchFullHistory(
                address: address, expectedConfirmedCount: info.confirmedTxCount)
            merged = TransactionMerger.apply([address: full], to: merged)
        }

        var updated = wallet
        updated.addresses = [Self.addressEntry(for: wallet, info: info)]
        updated.transactions = merged
        return updated
    }

    /// Full sync for a single-address wallet, for fresh scans and for resuming an
    /// interrupted one. Saves the balance right after the first request, then after
    /// every transaction page, so a restart continues where it left off.
    private func initialSyncSingleAddress(_ wallet: Wallet) async throws -> Wallet {
        let address = wallet.publicKey

        // 1. Current balance, persisted at once.
        let info = try await WalletAPIService.fetchAddressData(address: address)
        let entry = Self.addressEntry(for: wallet, info: info)
        // On a fresh scan this is empty; on resume it holds the saved progress.
        var txs = store.wallet(id: wallet.id)?.transactions ?? wallet.transactions
        savePartial(wallet.id, addresses: [entry], transactions: txs)

        // 2. First page: newest txs + mempool.
        let firstPage = try await WalletAPIService.fetchTransactions(address: address)
        txs = TransactionMerger.apply([address: firstPage], to: txs)
        savePartial(wallet.id, addresses: [entry], transactions: txs)

        // 3. Chain pages (older confirmed txs), cursor = oldest confirmed txid on
        //    hand, so a resume picks up exactly from the last saved page. Counts
        //    compare confirmed against confirmed; mempool txs would over-paginate.
        var cursor: String? = txs.lazy.filter(\.confirmed).count < info.confirmedTxCount
            ? txs.filter(\.confirmed).min(by: { ($0.blockTime ?? .max) < ($1.blockTime ?? .max) })?.txid
            : nil

        while let c = cursor {
            let page = try await WalletAPIService.fetchTransactions(address: address, startAfterTxID: c)
            if page.isEmpty { break }
            // Plain merge, no stale-pending pruning: a chain page holds no mempool txs.
            TransactionMerger.merge(page, into: &txs)
            savePartial(wallet.id, addresses: [entry], transactions: txs)

            if txs.lazy.filter(\.confirmed).count >= info.confirmedTxCount || page.count < 25 { break }
            cursor = page.last(where: \.confirmed)?.txid
        }

        var updated = wallet
        updated.addresses = [entry]
        updated.transactions = txs
        return updated
    }

    // MARK: - Errors

    private static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    static func friendlyMessage(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut:
                return String(localized: "Connection timed out. Pull to refresh to try again.")
            case .notConnectedToInternet, .networkConnectionLost:
                return String(localized: "No internet connection.")
            default:
                return String(localized: "Network error. Pull to refresh to try again.")
            }
        }
        if let apiError = error as? WalletAPIError {
            switch apiError {
            case .httpError(429, _):
                return String(localized: "Rate limited by server. Wait a moment and try again.")
            case .httpError(let code, _):
                return String(localized: "Server error \(code). Try again later.")
            default:
                return apiError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}
