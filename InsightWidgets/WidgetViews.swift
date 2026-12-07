//
//  WidgetViews.swift
//  InsightWidgets
//
//  Entry views for each widget + shared building blocks.
//  Home layouts are deliberately typographic — no decorative SF icons.
//

import WidgetKit
import SwiftUI
import UIKit
import Charts

// MARK: - Derived

extension NetworkSnapshot {
    /// Congestion label for the next-block fee.
    var feeCongestion: String {
        switch feeHigh {
        case ..<6:  return String(localized: "Low")
        case ..<25: return String(localized: "Medium")
        default:    return String(localized: "High")
        }
    }
}

// MARK: - Shared building blocks

/// The real Bitcoin logo PNG if present, otherwise nothing (never the SF glyph).
/// Add a transparent `BitcoinLogo` image set to InsightWidgets/Assets.xcassets.
struct BrandLogo: View {
    var size: CGFloat = 18
    var body: some View {
        if UIImage(named: "BitcoinLogo") != nil {
            Image("BitcoinLogo").resizable().scaledToFit().frame(width: size, height: size)
        } else {
            EmptyView()
        }
    }
}

/// Small, tracked, uppercase caption used as the header on home widgets.
struct HomeLabel: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text)
            .textCase(.uppercase)
            .font(.caption).fontWeight(.semibold)
            .tracking(0.8)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

/// Stacked label → value (→ optional sub) block. The home widgets' only unit.
struct StatBlock: View {
    let label: LocalizedStringKey
    let value: String
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .textCase(.uppercase)
                .font(.caption2).tracking(0.5).foregroundStyle(.secondary).lineLimit(1)
            Text(value)
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .minimumScaleFactor(0.6).lineLimit(1)
            if let sub {
                Text(sub).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
    }
}

/// Big rounded value, the focal number on a home widget.
struct BigValue: View {
    let text: String
    var size: CGFloat = 30
    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .bold, design: .rounded))
            .minimumScaleFactor(0.4).lineLimit(1)
    }
}

/// A tiny, axis-less trend line for the home widgets — the same minimal style as the
/// Dashboard's PriceSparkline, but rendered purely from a baked-in values array (a
/// widget can't fetch on render). Green when the window closed up, red when down,
/// based on the series' own endpoints. Renders nothing for a too-short series.
struct WidgetSparkline: View {
    let values: [Double]
    var height: CGFloat = 26

    private static let up = Color(red: 0.30, green: 0.78, blue: 0.47)
    private static let down = Color(red: 0.90, green: 0.33, blue: 0.33)

    private struct Pt: Identifiable { let id: Int; let v: Double }
    private var points: [Pt] { values.enumerated().map { Pt(id: $0.offset, v: $0.element) } }
    private var color: Color { (values.last ?? 0) >= (values.first ?? 0) ? Self.up : Self.down }

    var body: some View {
        if values.count >= 2, let lo = values.min(), let hi = values.max() {
            let pad = (hi - lo) == 0 ? max(abs(hi) * 0.05, 1) : (hi - lo) * 0.15
            Chart(points) { p in
                LineMark(x: .value("i", p.id), y: .value("v", p.v))
                    .foregroundStyle(color)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartLegend(.hidden)
            .frame(maxWidth: .infinity)
            .frame(height: height)
        }
    }
}

/// Monochrome sparkline for lock-screen (accessoryRectangular) widgets. The lock
/// screen renders in `.vibrant` mode (color is stripped), so this draws a single
/// tint-following line via `.foregroundStyle(.primary)` — no green/red. Direction
/// reads from the shape itself.
struct LockSparkline: View {
    let values: [Double]

    private struct Pt: Identifiable { let id: Int; let v: Double }
    private var points: [Pt] { values.enumerated().map { Pt(id: $0.offset, v: $0.element) } }

    var body: some View {
        if values.count >= 2, let lo = values.min(), let hi = values.max() {
            let pad = (hi - lo) == 0 ? max(abs(hi) * 0.05, 1) : (hi - lo) * 0.15
            Chart(points) { p in
                LineMark(x: .value("i", p.id), y: .value("v", p.v))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            .foregroundStyle(.primary)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: (lo - pad)...(hi + pad))
            .chartLegend(.hidden)
        }
    }
}

struct StaleDot: View {
    let stale: Bool
    var body: some View {
        if stale { Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(.secondary) }
    }
}

struct LockedView: View {
    let family: WidgetFamily
    var body: some View {
        // Tapping a locked widget opens the app's paywall.
        content.widgetURL(URL(string: "bitcoininsight://paywall"))
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:      Label("Premium", systemImage: "lock.fill")
        case .accessoryCircular:    Image(systemName: "lock.fill")
        case .accessoryRectangular: Label("Unlock in app", systemImage: "lock.fill")
        default:
            VStack(spacing: 6) {
                Image(systemName: "lock.fill").font(.title2).foregroundStyle(Color.btcOrange)
                Text("Premium").font(.headline)
                Text("Unlock in the app").font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// Deep-link from a single-metric widget into its matching in-app detail view, e.g.
/// `bitcoininsight://mempool`. Multi-metric bundle widgets pass nil — a tap then
/// just opens the app to whatever tab was last open.
enum WidgetLink {
    static func detail(_ host: String) -> URL? { URL(string: "bitcoininsight://\(host)") }
}

/// Gates every widget on premium + data. When unlocked, an optional `deepLink` makes
/// the whole widget open the matching in-app detail view on tap; the locked state
/// keeps its own paywall link, so the two never conflict.
struct WidgetGate<Content: View>: View {
    let family: WidgetFamily
    let entry: StatsEntry
    var deepLink: URL? = nil
    @ViewBuilder var content: (NetworkSnapshot) -> Content
    var body: some View {
        if !entry.isPremium {
            LockedView(family: family)
        } else if let snap = entry.snapshot {
            content(snap).widgetURL(deepLink)
        } else {
            ProgressView()
        }
    }
}

// MARK: - Price widget

struct PriceWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: StatsEntry

    var body: some View {
        WidgetGate(family: family, entry: entry, deepLink: WidgetLink.detail("price")) { snap in
            let price = snap.price(for: entry.currency)
            switch family {

            // Lock screen (unchanged look)
            case .accessoryInline:
                Text(WidgetFormat.pair(price, currency: entry.currency))
            case .accessoryCircular:
                VStack(spacing: 0) {
                    // Show the currency code (not "BTC"): priceCompact has no symbol,
                    // so the code is what tells a non-USD user the figure's currency.
                    Text(entry.currency.uppercased()).font(.system(size: 9, weight: .medium))
                    Text(WidgetFormat.priceCompact(price))
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .minimumScaleFactor(0.5).lineLimit(1)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text(WidgetFormat.pair(price, currency: entry.currency)).fontWeight(.semibold)
                    Text(verbatim: "\(snap.feeHigh) sat/vB · \(snap.feeCongestion)")
                    Text("Block \(WidgetFormat.number(snap.blockHeight))")
                }
                .font(.caption).lineLimit(1)

            // Home (clean, minimal, no icons, no timer)
            case .systemMedium:
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 6) { BrandLogo(size: 18); HomeLabel("BTC/\(entry.currency.uppercased())") }
                        Spacer(minLength: 8)
                        BigValue(text: WidgetFormat.price(price, currency: entry.currency), size: 38)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 12)
                    VStack(alignment: .leading, spacing: 12) {
                        StatBlock(label: "Fee", value: "\(snap.feeHigh) sat/vB", sub: snap.feeCongestion)
                        StatBlock(label: "Block", value: WidgetFormat.number(snap.blockHeight))
                    }
                }
            default: // systemSmall
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) { BrandLogo(size: 16); HomeLabel("BTC/\(entry.currency.uppercased())") }
                    Spacer(minLength: 6)
                    BigValue(text: WidgetFormat.price(price, currency: entry.currency), size: 30)
                    Spacer(minLength: 6)
                    StatBlock(label: "Fee", value: "\(snap.feeHigh) sat/vB", sub: snap.feeCongestion)
                }
            }
        }
    }
}

// MARK: - Network widget (no price)

struct NetworkWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: StatsEntry

    var body: some View {
        WidgetGate(family: family, entry: entry) { snap in
            let pct = Int(snap.halvingProgress * 100)
            // Percent as a plain string so the catalog key stays "Halving %@".
            let pctText = "\(pct)%"
            switch family {

            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("Block \(WidgetFormat.number(snap.blockHeight))").fontWeight(.semibold)
                    Text(verbatim: "\(snap.feeHigh) sat/vB · \(snap.feeCongestion)")
                    Text("Halving \(pctText)")
                }
                .font(.caption).lineLimit(1)

            case .systemMedium:
                VStack(alignment: .leading, spacing: 0) {
                    HomeLabel("Network")
                    Spacer(minLength: 10)
                    HStack(alignment: .top, spacing: 0) {
                        StatBlock(label: "Block", value: WidgetFormat.number(snap.blockHeight))
                        Spacer()
                        StatBlock(label: "Fee", value: "\(snap.feeHigh) sat/vB", sub: snap.feeCongestion)
                        Spacer()
                        StatBlock(label: "Halving", value: "\(pct)%")
                    }
                    Spacer(minLength: 0)
                }
            default: // systemSmall
                VStack(alignment: .leading, spacing: 12) {
                    HomeLabel("Network")
                    StatBlock(label: "Block", value: WidgetFormat.number(snap.blockHeight))
                    StatBlock(label: "Fee", value: "\(snap.feeHigh) sat/vB", sub: snap.feeCongestion)
                    StatBlock(label: "Halving", value: "\(pct)%")
                }
            }
        }
    }
}

// MARK: - Halving widget

struct HalvingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: StatsEntry

    var body: some View {
        WidgetGate(family: family, entry: entry, deepLink: WidgetLink.detail("halving")) { snap in
            let pct = Int(snap.halvingProgress * 100)
            let left = WidgetFormat.number(snap.blocksUntilHalving)
            // Percent as a plain string so catalog keys carry no escaped "%%".
            let pctText = "\(pct)%"
            switch family {

            case .accessoryInline:
                Text("Halving \(pctText) · \(left) blocks")
            case .accessoryCircular:
                Gauge(value: snap.halvingProgress) {
                    Image(systemName: "hourglass")
                } currentValueLabel: {
                    Text(verbatim: "\(pct)%").font(.system(.caption, design: .rounded))
                }
                .gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 2) {
                    Text("Halving countdown").fontWeight(.semibold)
                    Text("\(pctText) · \(left) blocks left")
                    Gauge(value: snap.halvingProgress) { EmptyView() }.gaugeStyle(.accessoryLinear)
                }
                .font(.caption)

            default: // systemSmall (home)
                VStack(alignment: .leading, spacing: 0) {
                    HomeLabel("Halving")
                    Spacer(minLength: 8)
                    BigValue(text: "\(pct)%", size: 34)
                    Spacer(minLength: 8)
                    ProgressView(value: snap.halvingProgress).tint(Color.btcOrange)
                    Text("\(left) blocks left")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        .padding(.top, 4)
                }
            }
        }
    }
}

// MARK: - Block height widget

struct BlockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: StatsEntry

    var body: some View {
        WidgetGate(family: family, entry: entry, deepLink: WidgetLink.detail("block")) { snap in
            switch family {

            case .accessoryInline:
                Text("Block \(WidgetFormat.number(snap.blockHeight))")
            case .accessoryCircular:
                VStack(spacing: 0) {
                    Text("BLOCK").font(.system(size: 9, weight: .medium))
                    Text(WidgetFormat.priceCompact(Double(snap.blockHeight)))
                        .font(.system(.caption, design: .rounded).weight(.bold))
                        .minimumScaleFactor(0.5).lineLimit(1)
                }
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text("Block height").font(.caption2).foregroundStyle(.secondary)
                    Text(WidgetFormat.number(snap.blockHeight))
                        .font(.system(.headline, design: .rounded))
                        .minimumScaleFactor(0.6).lineLimit(1)
                    Text("\(WidgetFormat.number(snap.blocksUntilHalving)) to halving")
                        .font(.caption2)
                }

            default: // systemSmall (home)
                VStack(alignment: .leading, spacing: 0) {
                    HomeLabel("Block height")
                    Spacer(minLength: 8)
                    BigValue(text: WidgetFormat.number(snap.blockHeight), size: 30)
                    Spacer(minLength: 8)
                    Text("\(WidgetFormat.number(snap.blocksUntilHalving)) to halving")
                        .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}
