//
//  HistoricalPriceStore.swift
//  BitcoinWidgets
//
//  Shared, cached source for mempool.space's full historical BTC price series,
//  reused by BOTH the Dashboard's 24h sparkline and the PriceDetailView chart so
//  the (large) `historical-price` response is fetched ONCE per currency and
//  shared. Opening the price detail right after the Dashboard has loaded is then
//  a cache hit instead of a second ~1.4 MB download.
//
//  mempool.space returns the WHOLE history in one response (~31k points, hourly
//  for the recent window → weekly far back). We parse + sort it once, cache it per
//  currency with a short TTL, and coalesce concurrent requests so the sparkline
//  and the chart asking at the same moment still trigger only one network call.
//
//  This is the app's primary price-history source — consistent with every other
//  chart, which all read mempool. CoinGecko stays a per-view fallback (the
//  sparkline uses it for the 24h window only if mempool is unavailable).
//
//  Far-past enrichment: mempool's history coarsens to ~weekly far back, so we ALSO
//  read our Supabase `price_history` table (dense daily back to 2011) and MERGE —
//  DB daily for the deep past, mempool for the recent window. This is purely
//  additive: if the Supabase read fails, the chart still works from mempool alone.
//

import Foundation
import OSLog

actor HistoricalPriceStore {
    static let shared = HistoricalPriceStore()

    private static let log = Logger(subsystem: "miotares.BitcoinWidgets", category: "PriceStore")

    /// One historical sample: a timestamp and the price in the requested currency.
    struct Point: Sendable {
        let date: Date
        let price: Double
    }

    private struct Entry {
        let points: [Point]
        let fetchedAt: Date
    }

    /// How long a cached series is served before a re-fetch. Matches the
    /// sparkline's periodic cadence, so navigating around within a few minutes
    /// reuses the same download.
    private let ttl: TimeInterval = 5 * 60

    private var cache: [String: Entry] = [:]
    private var inFlight: [String: Task<[Point], Never>] = [:]

    private init() {}

    /// Full ascending price history for `currency`. Returns a cached copy when one
    /// exists and is younger than the TTL, otherwise fetches from mempool.
    /// Concurrent callers for the same currency share a single network request.
    /// Returns an empty array if mempool is unreachable / returns nothing.
    func series(for currency: String) async -> [Point] {
        await fetchCoalesced(currency.uppercased(), ignoreCache: false)
    }

    /// A trailing-24h INTRADAY series for `currency`, for the price detail chart's
    /// "24H" range. Mirrors the Dashboard sparkline's source priority so all 19
    /// currencies get a smooth intraday curve (not a near-flat daily line):
    /// CoinGecko's ~5-min `days=1` chart (serves all currencies) → mempool's hourly
    /// 24h slice (the 7 it serves) → the USD-24h shape × today's FX ratio (the other
    /// 12, since BTC's 24h move is global). Returns [] only if every source fails.
    func intraday24h(for currency: String, forceRefresh: Bool = false) async -> [Point] {
        let cur = currency.uppercased()
        let cg = await Self.fetchCoinGecko24h(currency: cur)
        if cg.count >= 2 { return cg }
        // Fallback: mempool's hourly recent window, sliced to 24h. For the 12
        // currencies it doesn't serve the shared series is DB-daily (~2 pts/24h),
        // so require a genuinely intraday count before using it.
        let sliced = Self.slice24h(await fetchCoalesced(cur, ignoreCache: forceRefresh))
        if sliced.count >= Self.minIntradayPoints { return sliced }
        if cur != "USD", let fx = await latestFXRatio(currency: cur), fx > 0 {
            let usd = Self.slice24h(await fetchCoalesced("USD", ignoreCache: forceRefresh))
            if usd.count >= 2 {
                return usd.map { Point(date: $0.date, price: $0.price * fx) }
            }
        }
        return sliced   // whatever the (possibly sparse) mempool slice had beats nothing
    }

    /// A 24h slice with fewer points than this is daily DB data, not intraday.
    private static let minIntradayPoints = 6

    private func fetchCoalesced(_ key: String, ignoreCache: Bool) async -> [Point] {
        if !ignoreCache, let entry = cache[key], Date().timeIntervalSince(entry.fetchedAt) < ttl {
            return entry.points
        }
        // A fetch is already running for this currency — join it instead of
        // starting a second one (covers sparkline + chart racing on first appear).
        if let existing = inFlight[key] {
            return await existing.value
        }
        let task = Task<[Point], Never> {
            // mempool (gap-free, hourly-recent) + our Supabase price_history (dense
            // daily, deep past) fetched concurrently, then merged. Additive: if the
            // DB read fails the chart still works from mempool alone.
            async let mempool = Self.fetchMempool(currency: key)
            async let db = Self.fetchPriceHistoryDB(currency: key)
            return Self.merge(mempool: await mempool, db: await db)
        }
        inFlight[key] = task
        let points = await task.value
        inFlight[key] = nil
        Self.log.debug("series [\(key, privacy: .public)] merged points=\(points.count) first=\(points.first.map { ISO8601DateFormatter().string(from: $0.date) } ?? "-", privacy: .public)")
        if !points.isEmpty {
            cache[key] = Entry(points: points, fetchedAt: Date())
        }
        return points
    }

    /// mempool's whole `historical-price` series, ascending. [] on any failure.
    private static func fetchMempool(currency: String) async -> [Point] {
        guard let samples = try? await MempoolAPI.historicalPrice(currency: currency) else { return [] }
        log.debug("mempool historical fetch [\(currency, privacy: .public)] points=\(samples.count)")
        return samples.map { Point(date: $0.date, price: $0.price) }.sorted { $0.date < $1.date }
    }

    // MARK: - Intraday (24h) helpers

    /// CoinGecko's trailing-24h chart (~5-min granularity, serves all currencies).
    /// [] on any failure so `intraday24h` falls back to mempool / FX.
    private static func fetchCoinGecko24h(currency: String) async -> [Point] {
        guard let url = URL(string: "https://api.coingecko.com/api/v3/coins/bitcoin/market_chart?vs_currency=\(currency.lowercased())&days=1")
        else { return [] }
        nonisolated struct Response: Decodable { let prices: [[Double]] }
        guard let decoded = try? await HTTPClient.decode(from: url, as: Response.self) else { return [] }
        return decoded.prices.compactMap { pair -> Point? in
            guard pair.count == 2, pair[1] > 0 else { return nil }   // CoinGecko timestamps are ms
            return Point(date: Date(timeIntervalSince1970: pair[0] / 1000), price: pair[1])
        }
    }

    /// Trailing-24h slice of an ascending full history.
    private static func slice24h(_ series: [Point]) -> [Point] {
        guard let latest = series.last?.date else { return [] }
        let cutoff = latest.addingTimeInterval(-24 * 3_600)
        return series.filter { $0.date >= cutoff }
    }

    // MARK: - Supabase price_history (dense daily, deep past)

    /// Parses the table's `day` column ("yyyy-MM-dd", UTC).
    private static let dbDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Read our backfilled daily series for `currency` from Supabase (read-only,
    /// anon). The column is the lowercased currency code. Empty on any failure —
    /// the caller then just uses mempool (the chart degrades gracefully).
    private static func fetchPriceHistoryDB(currency: String) async -> [Point] {
        let cur = currency.lowercased()
        var pts: [Point] = []
        let pageSize = 1000          // PostgREST caps a response at 1000 rows
        var offset = 0
        while offset <= 50_000 {     // safety cap (~50k rows max)
            guard let url = BackendConfig.restURL(
                    "price_history?select=day,\(cur)&order=day.asc&limit=\(pageSize)&offset=\(offset)"),
                  let data = try? await HTTPClient.data(BackendConfig.request(url, timeout: 20)),
                  let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  !rows.isEmpty else { break }
            for row in rows {
                guard let dayStr = row["day"] as? String,
                      let date = dbDayFormatter.date(from: dayStr),
                      let price = (row[cur] as? NSNumber)?.doubleValue, price > 0 else { continue }
                pts.append(Point(date: date, price: price))
            }
            if rows.count < pageSize { break }   // last page
            offset += pageSize
        }
        log.debug("price_history DB fetch [\(currency, privacy: .public)] rows=\(pts.count)")
        return pts
    }

    // MARK: - FX ratios (for currencies mempool doesn't serve)

    private var fxRatios: (ratios: [String: Double], fetchedAt: Date)?
    /// price_history gains one row per day, so an hour-old copy is current enough.
    private let fxTTL: TimeInterval = 60 * 60

    /// USD→currency FX ratio for every offered currency, from the most recent
    /// price_history row (cur / usd: two BTC prices on the same day, so their
    /// ratio is the FX rate). Lets a live fiat price be derived as liveUSD × ratio
    /// for currencies mempool doesn't serve. Keyed by ISO code, USD excluded.
    /// Cached for an hour; empty on failure.
    func latestFXRatios() async -> [String: Double] {
        if let cached = fxRatios, Date().timeIntervalSince(cached.fetchedAt) < fxTTL {
            return cached.ratios
        }
        guard let url = BackendConfig.restURL("price_history?select=*&order=day.desc&limit=1"),
              let data = try? await HTTPClient.data(BackendConfig.request(url)),
              let row = (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]])?.first,
              let usd = (row["usd"] as? NSNumber)?.doubleValue, usd > 0
        else { return fxRatios?.ratios ?? [:] }

        var ratios: [String: Double] = [:]
        for currency in FiatCurrency.allCases where currency != .usd {
            if let value = (row[currency.apiKey] as? NSNumber)?.doubleValue, value > 0 {
                ratios[currency.code] = value / usd
            }
        }
        fxRatios = (ratios, Date())
        return ratios
    }

    /// FX ratio for one currency (nil for USD or when unknown).
    func latestFXRatio(currency: String) async -> Double? {
        await latestFXRatios()[currency.uppercased()]
    }

    /// Gap-fill the (sparse far-past) mempool series with our dense daily DB series:
    /// add a DB point ONLY for UTC days mempool doesn't already cover. This fills
    /// mempool's weekly far-past gaps with daily points while leaving its dense,
    /// hourly recent window untouched (no resolution downgrade), and never creates
    /// a hole. mempool stays the backbone, so a missing/partial DB just means fewer
    /// filled days, never a broken chart.
    private static func merge(mempool: [Point], db: [Point]) -> [Point] {
        guard !db.isEmpty else { return mempool }
        guard !mempool.isEmpty else { return db }
        func dayKey(_ d: Date) -> Int { Int(d.timeIntervalSince1970 / 86_400) }
        var covered = Set<Int>(minimumCapacity: mempool.count)
        for p in mempool { covered.insert(dayKey(p.date)) }
        let extra = db.filter { !covered.contains(dayKey($0.date)) }
        guard !extra.isEmpty else { return mempool }
        return (mempool + extra).sorted { $0.date < $1.date }
    }
}
