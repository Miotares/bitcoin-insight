//
//  InsightWidgets.swift
//  InsightWidgets
//
//  Widget bundle members + shared support (formatting, timeline provider).
//  Views live in WidgetViews.swift.
//

import WidgetKit
import SwiftUI

// MARK: - Brand

extension Color {
    static let btcOrange = Color(red: 247 / 255, green: 147 / 255, blue: 26 / 255)
    /// Semantic up/down for price moves and trend lines on home widgets.
    static let widgetUp = Color(red: 0.30, green: 0.78, blue: 0.47)
    static let widgetDown = Color(red: 0.90, green: 0.33, blue: 0.33)
}

// MARK: - Formatting helpers

enum WidgetFormat {
    static func price(_ value: Double, currency: String) -> String {
        value.formatted(.currency(code: currency).precision(.fractionLength(0)))
    }

    /// Compact price for tiny surfaces, e.g. 63873 → "64K". Covers up to T so
    /// high-magnitude currencies (IDR ≈ 1.1e9, KRW ≈ 9.6e7) don't overflow the M
    /// tier into a nonsensical "1122.6M".
    static func priceCompact(_ value: Double) -> String {
        switch value {
        case 1_000_000_000_000...: return decimal(value / 1_000_000_000_000, digits: 1) + "T"
        case 1_000_000_000...:     return decimal(value / 1_000_000_000, digits: 1) + "B"
        case 1_000_000...:         return decimal(value / 1_000_000, digits: 1) + "M"
        case 1_000...:             return decimal(value / 1_000, digits: 0) + "K"
        default:                   return String(Int(value))
        }
    }

    /// Compact price with the app's currency symbol (FiatCurrency.formatSymbol) on
    /// the side the device locale puts it: "$64K" in en_US, "55K €" in de_DE.
    /// nil when the currency has no symbol of its own (CHF, JPY, ...: formatSymbol
    /// is the ISO code), so the caller can show the code on its own line instead.
    static func priceCompactSymbol(_ value: Double, currency: String) -> String? {
        let fiat = FiatCurrency.resolve(currency)
        let symbol = fiat.formatSymbol
        guard symbol != fiat.code else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencySymbol = symbol
        let sample = formatter.string(from: 1) ?? symbol
        let compact = priceCompact(value)
        if sample.hasPrefix(symbol) {
            let spaced = sample.dropFirst(symbol.count).first?.isWhitespace ?? false
            return symbol + (spaced ? "\u{00A0}" : "") + compact
        }
        let spaced = sample.dropLast(symbol.count).last?.isWhitespace ?? true
        return compact + (spaced ? "\u{00A0}" : "") + symbol
    }

    /// 24h price change with a direction arrow, e.g. "▲ 1.2%" (locale-aware percent).
    static func change(_ percent: Double) -> String {
        let arrow = percent >= 0 ? "▲" : "▼"
        return "\(arrow) " + (abs(percent) / 100).formatted(.percent.precision(.fractionLength(1)))
    }

    /// Decimal with fixed fraction digits in the device locale (1.5 in en_US, 1,5 in de_DE),
    /// matching `number` and the app's Formatters instead of `String(format:)`'s fixed ".".
    static func decimal(_ value: Double, digits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).grouping(.never))
    }

    static func number(_ value: Int) -> String {
        value.formatted(.number)
    }

    static func compact(_ value: Int) -> String { priceCompact(Double(value)) }

    static func hashrate(_ hps: Double) -> String {
        let units = ["H/s", "KH/s", "MH/s", "GH/s", "TH/s", "PH/s", "EH/s", "ZH/s"]
        var v = hps, i = 0
        while v >= 1000 && i < units.count - 1 { v /= 1000; i += 1 }
        return "\(decimal(v, digits: 0)) \(units[i])"
    }

    static func difficulty(_ d: Double) -> String {
        if d >= 1e12 { return decimal(d / 1e12, digits: 1) + " T" }
        if d >= 1e9  { return decimal(d / 1e9, digits: 1) + " G" }
        return number(Int(d))
    }

    static func btc(_ sats: Int) -> String {
        number(Int((Double(sats) / Double(BitcoinConsensus.satsPerBTC)).rounded())) + " BTC"
    }
}

// MARK: - Derived data (halving + fees)

extension NetworkSnapshot {
    var blocksUntilHalving: Int { BitcoinConsensus.blocksUntilHalving(at: blockHeight) }
    var halvingProgress: Double { BitcoinConsensus.halvingProgress(at: blockHeight) }

    /// The fee tiers as mempool presents them (priority): low = 1h, high = next block.
    var feeLow: Int { feeHour }
    var feeMedium: Int { feeHalfHour }
    var feeHigh: Int { feeFast }
}

// MARK: - Derived (market + supply)

extension NetworkSnapshot {
    /// Moscow Time: sats per 1 US dollar. USD by definition, so it ignores the
    /// user's selected currency (same as the in-app Dashboard card and detail view).
    var moscowTime: Int {
        Int(BitcoinConsensus.satsPerFiat(price: price(for: FiatCurrency.usd.code)))
    }

    /// Circulating supply in BTC, computed from the block height.
    var circulatingSupply: Double { BitcoinConsensus.supplyBTC(afterBlocks: blockHeight) }

    var supplyPercent: Double { BitcoinConsensus.supplyPercent(afterBlocks: blockHeight) }
}

// MARK: - Timeline

struct StatsEntry: TimelineEntry {
    let date: Date
    let snapshot: NetworkSnapshot?
    let currency: String
    let isPremium: Bool
    /// Price widgets: show the 24h change (a widget option, on by default).
    var showChange = true
    /// Lock screen look (a widget option, Bold by default).
    var style: LockStyle = .bold

    /// The 24h change to show, or nil when switched off or the series is missing.
    func change(_ snapshot: NetworkSnapshot) -> Double? {
        showChange ? snapshot.priceChange24h : nil
    }
}

/// Fetch, cache and premium logic shared by the static widgets (Provider) and the
/// configurable widgets (IntentStatsProvider), which add currency, the 24h change
/// and the lock screen style.
enum StatsTimeline {
    static func placeholder() -> StatsEntry {
        StatsEntry(date: Date(), snapshot: .preview, currency: "USD", isPremium: true)
    }

    static func snapshotEntry(currency: String, showChange: Bool = true, style: LockStyle = .bold,
                              isPreview: Bool) -> StatsEntry {
        StatsEntry(
            date: Date(),
            snapshot: AppGroupStore.loadCachedSnapshot() ?? .preview,
            currency: currency,
            isPremium: isPreview ? true : AppGroupStore.isPremium,
            showChange: showChange,
            style: style
        )
    }

    static func timeline(currency: String, showChange: Bool = true,
                         style: LockStyle = .bold) async -> Timeline<StatsEntry> {
        guard AppGroupStore.isPremium else {
            let entry = StatsEntry(date: Date(), snapshot: nil, currency: currency, isPremium: false)
            return Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(6 * 3600)))
        }

        var snapshot = AppGroupStore.loadCachedSnapshot()
        do {
            let fresh = try await NetworkClient.fetchSnapshot()
            AppGroupStore.saveCachedSnapshot(fresh)
            snapshot = fresh
        } catch {
            // keep the last good snapshot, never blank
        }

        let entry = StatsEntry(date: Date(), snapshot: snapshot, currency: currency,
                               isPremium: true, showChange: showChange, style: style)
        // Request a tight cadence; WidgetKit still throttles to ~15-60 min.
        let next = Date().addingTimeInterval(snapshot == nil ? 2 * 60 : 5 * 60)
        return Timeline(entries: [entry], policy: .after(next))
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> StatsEntry {
        StatsTimeline.placeholder()
    }

    func getSnapshot(in context: Context, completion: @escaping (StatsEntry) -> Void) {
        completion(StatsTimeline.snapshotEntry(currency: AppGroupStore.preferredCurrency,
                                               isPreview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatsEntry>) -> Void) {
        Task {
            completion(await StatsTimeline.timeline(currency: AppGroupStore.preferredCurrency))
        }
    }
}

// MARK: - Widgets

/// Price-focused widget (kept kind "InsightWidgets" so existing placements survive).
struct InsightWidgets: Widget {
    let kind = "InsightWidgets"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: PriceWidgetIntent.self, provider: IntentStatsProvider<PriceWidgetIntent>()) { entry in
            PriceWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Bitcoin Price")
        .description("Live BTC price in the currency you choose, with the 24h change.")
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryInline, .accessoryCircular, .accessoryRectangular
        ])
    }
}

/// Price with a 24h trend sparkline — clean price + chart, no fee/block clutter.
struct PriceChartWidget: Widget {
    let kind = "InsightPriceChart"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: PriceWidgetIntent.self, provider: IntentStatsProvider<PriceWidgetIntent>()) { entry in
            PriceChartWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Price Chart")
        .description("BTC price with a 24-hour trend line.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

/// No-price network widget: block height, fees, halving %.
struct NetworkWidget: Widget {
    let kind = "InsightNetwork"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            NetworkWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Network")
        .description("Block height, fees and halving progress.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

/// Halving countdown.
struct HalvingWidget: Widget {
    let kind = "InsightHalving"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            HalvingWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Halving Countdown")
        .description("Progress toward the next halving.")
        .supportedFamilies([.systemSmall, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

/// Block height.
struct BlockHeightWidget: Widget {
    let kind = "InsightBlock"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            BlockWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Block Height")
        .description("The current Bitcoin block height.")
        .supportedFamilies([.systemSmall, .accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}

// MARK: - More single-metric widgets

struct MoscowWidget: Widget {
    let kind = "InsightMoscow"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            MoscowWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Moscow Time")
        .description("Sats per US dollar.")
        .supportedFamilies([.systemSmall, .accessoryInline, .accessoryRectangular])
    }
}

struct FeesWidget: Widget {
    let kind = "InsightFees"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            FeesWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Fees")
        .description("Recommended fees (low / medium / high).")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct HashrateWidget: Widget {
    let kind = "InsightHashrate"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            HashrateWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Hashrate")
        .description("Network hashrate.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct MempoolWidget: Widget {
    let kind = "InsightMempool"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            MempoolWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Mempool")
        .description("Unconfirmed transactions.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct SupplyWidget: Widget {
    let kind = "InsightSupply"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: StyleWidgetIntent.self, provider: IntentStatsProvider<StyleWidgetIntent>()) { entry in
            SupplyWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Circulating Supply")
        .description("Mined supply toward 21M.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct LightningWidget: Widget {
    let kind = "InsightLightning"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            LightningWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Lightning")
        .description("Lightning Network capacity, nodes and channels.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Themed bundles

struct MiningWidget: Widget {
    let kind = "InsightMining"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MiningWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Mining")
        .description("Hashrate, difficulty and the next adjustment.")
        .supportedFamilies([.systemMedium])
    }
}

struct MarketWidget: Widget {
    let kind = "InsightMarket"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            MarketWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Market")
        .description("Price, Moscow time and supply.")
        .supportedFamilies([.systemMedium])
    }
}

struct OverviewWidget: Widget {
    let kind = "InsightOverview"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            OverviewWidgetView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Overview")
        .description("The key Bitcoin stats at a glance.")
        .supportedFamilies([.systemLarge])
    }
}

// MARK: - Previews

#Preview("Price", as: .systemSmall) {
    InsightWidgets()
} timeline: {
    StatsEntry(date: .now, snapshot: .preview, currency: "USD", isPremium: true)
}

#Preview("Network", as: .systemMedium) {
    NetworkWidget()
} timeline: {
    StatsEntry(date: .now, snapshot: .preview, currency: "USD", isPremium: true)
}

// Lock-screen widgets with the text-left / monochrome-sparkline-right layout.
#Preview("Mempool Lock", as: .accessoryRectangular) {
    MempoolWidget()
} timeline: {
    StatsEntry(date: .now, snapshot: .preview, currency: "USD", isPremium: true)
}

#Preview("Hashrate Lock", as: .accessoryRectangular) {
    HashrateWidget()
} timeline: {
    StatsEntry(date: .now, snapshot: .preview, currency: "USD", isPremium: true)
}

#Preview("Price Chart Lock", as: .accessoryRectangular) {
    PriceChartWidget()
} timeline: {
    StatsEntry(date: .now, snapshot: .preview, currency: "USD", isPremium: true)
}

#Preview("Price Chart Home", as: .systemSmall) {
    PriceChartWidget()
} timeline: {
    StatsEntry(date: .now, snapshot: .preview, currency: "USD", isPremium: true)
}
