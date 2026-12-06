//
//  NetworkStatsStore.swift
//  BitcoinWidgets
//
//  The app's single source of live network stats: price per currency, tip
//  height, mempool, fees, difficulty, hashrate and Lightning. It polls every
//  10 s while the app is in the foreground (started/stopped by the app's scene
//  phase) and is shared by the Dashboard, every detail screen, the Wallet tab
//  (fiat values + refresh on a new block) and Explore. Detail screens used to
//  run their own 10 s timers against the same endpoints; now they just read here.
//

import Foundation
import Combine
import OSLog

@MainActor
final class NetworkStatsStore: ObservableObject {
    static let shared = NetworkStatsStore()

    /// Tiny multiplier applied to displayed BTC prices so the value isn't a flat
    /// integer (mempool returns whole numbers, so an unadjusted price always ends
    /// in .00). Every surface shows prices through `displayPrice(for:)`, so the
    /// Dashboard, detail screens and wallet valuations always agree.
    static let priceDisplayMultiplier: Double = 1.00025

    static let pollInterval: Duration = .seconds(10)

    // MARK: - Published state

    /// Raw BTC price per ISO code (no display multiplier). The 7 mempool
    /// currencies are live; the other 12 are live USD × the latest daily FX ratio.
    @Published private(set) var prices: [String: Double] = [:]
    @Published private(set) var blockHeight: Int = 0
    @Published private(set) var mempool: MempoolInfo?
    @Published private(set) var fees: RecommendedFees?
    /// 10th / 25th / 50th / 75th / 90th percentile fee rate of the next block.
    @Published private(set) var feePercentiles: [Double] = []
    @Published private(set) var difficultyAdjustment: DifficultyAdjustment?
    @Published private(set) var difficulty: Double = 0
    @Published private(set) var hashrate: Double = 0
    @Published private(set) var lightning: LightningStats?
    /// Set when the last refresh couldn't reach mempool.space at all.
    @Published private(set) var lastError: String?

    private let settings: SettingsManager
    private var pollTask: Task<Void, Never>?
    private static let log = Logger(subsystem: "miotares.BitcoinWidgets", category: "NetworkStats")

    init(settings: SettingsManager? = nil) {
        let settings = settings ?? .shared
        self.settings = settings
    }

    // MARK: - Derived values

    /// Price including the cosmetic display multiplier; 0 until the first fetch.
    func displayPrice(for currencyCode: String) -> Double {
        (prices[currencyCode.uppercased()] ?? 0) * Self.priceDisplayMultiplier
    }

    /// Display price in the user's preferred currency.
    var livePrice: Double { displayPrice(for: settings.preferredCurrency) }

    /// Sats per 1 unit of `currencyCode` (Moscow Time), nil without a price.
    func moscowTime(for currencyCode: String) -> Double? {
        guard let price = prices[currencyCode.uppercased()], price > 0 else { return nil }
        return BitcoinConsensus.satsPerFiat(price: price)
    }

    /// Fiat value of `sats` in the preferred currency, nil until a price landed.
    func fiatValue(sats: Int) -> Double? {
        let price = livePrice
        guard price > 0 else { return nil }
        return Double(sats) / Double(BitcoinConsensus.satsPerBTC) * price
    }

    var circulatingSupply: Double { BitcoinConsensus.supplyBTC(afterBlocks: blockHeight) }
    var supplyPercent: Double { BitcoinConsensus.supplyPercent(afterBlocks: blockHeight) }
    var blocksUntilHalving: Int { BitcoinConsensus.blocksUntilHalving(at: blockHeight) }
    var halvingProgress: Double { BitcoinConsensus.halvingProgress(at: blockHeight) }

    // MARK: - Polling

    /// Starts the foreground poll (idempotent). Refreshes immediately.
    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: Self.pollInterval)
            }
        }
    }

    /// Stops the poll when the app leaves the foreground.
    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Fetches every stat concurrently. Each one keeps its previous value when its
    /// request fails, so a transient error never blanks the screen.
    func refresh() async {
        async let priceRefresh: Void = refreshPrices()
        async let height = try? MempoolAPI.tipHeight()
        async let mempool = try? MempoolAPI.mempool()
        async let fees = try? MempoolAPI.recommendedFees()
        async let blocks = try? MempoolAPI.projectedBlocks()
        async let adjustment = try? MempoolAPI.difficultyAdjustment()
        async let mining = try? MempoolAPI.hashrate(period: "3d")
        async let lightning = try? MempoolAPI.lightningLatest()

        if let height = await height { blockHeight = height }
        if let mempool = await mempool { self.mempool = mempool }
        if let fees = await fees { self.fees = fees }
        if let range = await blocks?.first?.feeRange, range.count >= 7 {
            feePercentiles = Array(range[1...5])
        }
        if let adjustment = await adjustment { difficultyAdjustment = adjustment }
        if let mining = await mining {
            difficulty = mining.currentDifficulty
            hashrate = mining.currentHashrate
        }
        if let lightning = await lightning { self.lightning = lightning }
        await priceRefresh
    }

    // MARK: - Prices

    private func refreshPrices() async {
        do {
            var merged = prices
            let live = try await MempoolAPI.prices()
            merged.merge(live) { _, new in new }
            // The other currencies: live USD × today's FX ratio from price_history,
            // the same method mempool uses, and independent of CoinGecko.
            if let usd = live[FiatCurrency.usd.code] {
                let ratios = await HistoricalPriceStore.shared.latestFXRatios()
                for (code, ratio) in ratios where live[code] == nil {
                    merged[code] = usd * ratio
                }
            }
            prices = merged
            lastError = nil
            // CoinGecko only when the preferred currency still has no price.
            if prices[settings.preferredCurrency.uppercased()] == nil {
                await refreshPricesFromCoinGecko()
            }
        } catch {
            Self.log.error("mempool prices failed: \(error.localizedDescription, privacy: .public)")
            lastError = error.localizedDescription
            await refreshPricesFromCoinGecko()
        }
    }

    /// Last-resort fallback: the preferred currency + USD from CoinGecko.
    private func refreshPricesFromCoinGecko() async {
        let currency = FiatCurrency.resolve(settings.preferredCurrency)
        guard let url = URL(string:
            "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=\(currency.apiKey),usd"),
              let decoded: [String: [String: Double]] = try? await HTTPClient.decode(from: url),
              let quotes = decoded["bitcoin"] else { return }
        var merged = prices
        if let price = quotes[currency.apiKey] { merged[currency.code] = price }
        if let usd = quotes["usd"] { merged[FiatCurrency.usd.code] = usd }
        prices = merged
    }
}
