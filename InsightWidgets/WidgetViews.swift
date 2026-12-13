//
//  WidgetViews.swift
//  InsightWidgets
//
//  Entry views for each widget + shared building blocks.
//  Home layouts are deliberately typographic — no decorative SF icons.
//  Lock screen layouts show one value per widget (LockStat), big in the Bold
//  style so they stay readable at a glance, small in the Minimal style.
//

import WidgetKit
import SwiftUI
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

/// 24h price change on home widgets: "▲ 1.2%" in green or red, then a small "24h".
struct ChangeLabel: View {
    let percent: Double
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: WidgetFormat.change(percent))
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .foregroundStyle(percent >= 0 ? Color.widgetUp : Color.widgetDown)
            Text("24h").font(.caption2).foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }
}

extension EnvironmentValues {
    /// The lock screen style a widget's options picked (set by WidgetGate).
    @Entry var lockStyle: LockStyle = .bold
}

/// Lock screen rectangular layout: a small label, one value and at most one small
/// line below. Bold makes the value big; Minimal keeps the quiet, small scale.
/// Leading-aligned so every lock screen widget lines up.
struct LockStat: View {
    @Environment(\.lockStyle) private var style
    let label: Text
    let value: String
    var sub: Text? = nil
    var body: some View {
        let bold = style == .bold
        VStack(alignment: .leading, spacing: bold ? 0 : 1) {
            label
                .font(bold ? .caption.weight(.semibold) : .caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(verbatim: value)
                .font(.system(bold ? .title3 : .headline, design: .rounded).weight(bold ? .bold : .semibold))
                .minimumScaleFactor(0.5).lineLimit(1)
            if let sub {
                sub.font(bold ? .caption : .caption2).minimumScaleFactor(0.7).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Lock screen circular layout: an optional small top line and one compact value.
/// Bold sits on the system disc with a big value; Minimal is small, without disc.
struct CircularValue: View {
    @Environment(\.lockStyle) private var style
    var top: Text? = nil
    let value: String
    var body: some View {
        let bold = style == .bold
        ZStack {
            if bold { AccessoryWidgetBackground() }
            VStack(spacing: bold ? -1 : 0) {
                if let top {
                    top.font(.system(size: bold ? 10 : 9, weight: bold ? .semibold : .medium)).lineLimit(1)
                }
                Text(verbatim: value)
                    .font(.system(bold ? .title3 : .caption, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.5).lineLimit(1)
            }
            .padding(.horizontal, 6)
        }
    }
}

/// The 24h change as a lock screen sub line: "▲ 1.2% 24h".
func lockChange(_ percent: Double?) -> Text? {
    guard let percent else { return nil }
    return Text(verbatim: WidgetFormat.change(percent) + " ") + Text("24h")
}

/// A tiny, axis-less trend line for the home widgets — the same minimal style as the
/// Dashboard's PriceSparkline, but rendered purely from a baked-in values array (a
/// widget can't fetch on render). Green when the window closed up, red when down,
/// based on the series' own endpoints. Renders nothing for a too-short series.
struct WidgetSparkline: View {
    let values: [Double]
    var height: CGFloat = 26

    private struct Pt: Identifiable { let id: Int; let v: Double }
    private var points: [Pt] { values.enumerated().map { Pt(id: $0.offset, v: $0.element) } }
    private var color: Color { (values.last ?? 0) >= (values.first ?? 0) ? .widgetUp : .widgetDown }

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

struct LockedView: View {
    let family: WidgetFamily
    var body: some View {
        // Tapping a locked widget opens the app's paywall.
        content.widgetURL(URL(string: "bitcoininsight://paywall"))
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            Label("Premium", systemImage: "lock.fill")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "lock.fill").font(.title3)
            }
        case .accessoryRectangular:
            // Same type scale as the unlocked lock screen widgets (LockStat).
            VStack(alignment: .leading, spacing: 0) {
                Text("Premium")
                    .font(.caption).fontWeight(.semibold).foregroundStyle(.secondary)
                Label("Unlock in app", systemImage: "lock.fill")
                    .font(.system(.headline, design: .rounded))
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
            content(snap).widgetURL(deepLink).environment(\.lockStyle, entry.style)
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
            let priceText = WidgetFormat.price(price, currency: entry.currency)
            let code = entry.currency.uppercased()
            let change = entry.change(snap)
            switch family {

            // Lock screen: the price is the one big value.
            case .accessoryInline:
                Text(verbatim: [priceText, change.map(WidgetFormat.change)]
                    .compactMap { $0 }.joined(separator: " "))
            case .accessoryCircular:
                if let compact = WidgetFormat.priceCompactSymbol(price, currency: entry.currency) {
                    CircularValue(value: compact)
                } else {
                    // No symbol of its own (CHF, JPY, ...): the code names the currency.
                    CircularValue(top: Text(verbatim: code), value: WidgetFormat.priceCompact(price))
                }
            case .accessoryRectangular:
                LockStat(label: Text(verbatim: "BTC/\(code)"), value: priceText, sub: lockChange(change))

            // Home (clean, minimal, no icons, no timer)
            case .systemMedium:
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HomeLabel("BTC/\(code)")
                        Spacer(minLength: 8)
                        BigValue(text: priceText, size: 38)
                        if let change { ChangeLabel(percent: change).padding(.top, 2) }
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
                    HomeLabel("BTC/\(code)")
                    Spacer(minLength: 6)
                    BigValue(text: priceText, size: 30)
                    Spacer(minLength: 6)
                    if let change {
                        ChangeLabel(percent: change)
                    } else {
                        StatBlock(label: "Fee", value: "\(snap.feeHigh) sat/vB", sub: snap.feeCongestion)
                    }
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
                LockStat(label: Text("Block"),
                         value: WidgetFormat.number(snap.blockHeight),
                         sub: Text(verbatim: "\(snap.feeHigh) sat/vB   ") + Text("Halving \(pctText)"))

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
            default: // systemSmall: three stats without sub lines, so nothing has to shrink
                VStack(alignment: .leading, spacing: 0) {
                    HomeLabel("Network")
                    Spacer(minLength: 4)
                    StatBlock(label: "Block", value: WidgetFormat.number(snap.blockHeight))
                    Spacer(minLength: 4)
                    StatBlock(label: "Fee", value: "\(snap.feeHigh) sat/vB")
                    Spacer(minLength: 4)
                    StatBlock(label: "Halving", value: "\(pct)%")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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
            switch family {

            case .accessoryInline:
                Text("Halving in \(left) blocks")
            case .accessoryCircular:
                Gauge(value: snap.halvingProgress) {
                    Image(systemName: "hourglass")
                } currentValueLabel: {
                    Text(verbatim: "\(pct)%").font(.system(.caption, design: .rounded))
                }
                .gaugeStyle(.accessoryCircular)
            case .accessoryRectangular:
                LockStat(label: Text("Halving"), value: "\(pct)%", sub: Text("\(left) blocks left"))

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
                CircularValue(top: Text("BLOCK"), value: WidgetFormat.priceCompact(Double(snap.blockHeight)))
            case .accessoryRectangular:
                LockStat(label: Text("Block height"),
                         value: WidgetFormat.number(snap.blockHeight),
                         sub: Text("\(WidgetFormat.number(snap.blocksUntilHalving)) to halving"))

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
