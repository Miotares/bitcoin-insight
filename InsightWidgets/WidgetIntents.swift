//
//  WidgetIntents.swift
//  InsightWidgets
//
//  "Edit Widget" options. Every lock screen widget picks its style (Bold or
//  Minimal); the two price widgets also pick a currency and the 24h change.
//  Defaults keep a widget placed before these options existed working unchanged.
//
//  Testing on an iOS 26 simulator: an ad-hoc signed build never receives the
//  chosen options (linkd rejects the extension, "requiresValidBundle"), so the
//  widget falls back to the defaults. Sign the build with a team identity, or use
//  an iOS 27 simulator or a device.
//

import AppIntents
import WidgetKit

/// How a widget looks on the Lock Screen. Home sizes ignore it.
enum LockStyle: String, AppEnum {
    /// One big, bold value.
    case bold
    /// The small, quiet type scale.
    case minimal

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static let caseDisplayRepresentations: [LockStyle: DisplayRepresentation] = [
        .bold: "Bold",
        .minimal: "Minimal",
    ]
}

/// The 19 app currencies plus "App currency", which follows the app setting.
enum WidgetCurrency: String, AppEnum {
    case app
    case usd = "USD", eur = "EUR", gbp = "GBP", jpy = "JPY", chf = "CHF"
    case aud = "AUD", cad = "CAD", cny = "CNY", hkd = "HKD", sek = "SEK"
    case brl = "BRL", inr = "INR", mxn = "MXN", krw = "KRW", thb = "THB"
    case idr = "IDR", turkishLira = "TRY", czk = "CZK", pln = "PLN"

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Currency"

    // Literal labels (App Intents metadata needs constants), same as the app's
    // Settings picker (FiatCurrency.pickerLabel).
    static let caseDisplayRepresentations: [WidgetCurrency: DisplayRepresentation] = [
        .app: "App currency",
        .usd: "USD ($)", .eur: "EUR (€)", .gbp: "GBP (£)", .jpy: "JPY (¥)", .chf: "CHF (Fr)",
        .aud: "AUD ($)", .cad: "CAD ($)", .cny: "CNY (¥)", .hkd: "HKD ($)", .sek: "SEK (kr)",
        .brl: "BRL (R$)", .inr: "INR (₹)", .mxn: "MXN (Mex$)", .krw: "KRW (₩)", .thb: "THB (฿)",
        .idr: "IDR (Rp)", .turkishLira: "TRY (₺)", .czk: "CZK (Kč)", .pln: "PLN (zł)",
    ]

    /// ISO code to show: the app's currency for `.app`.
    var code: String { self == .app ? AppGroup.preferredCurrency : rawValue }
}

/// What a configurable widget's timeline needs from its intent.
protocol StatsWidgetIntent: WidgetConfigurationIntent {
    var currencyCode: String { get }
    var showChange: Bool { get }
    var style: LockStyle { get }
}

/// Bitcoin Price and Price Chart.
struct PriceWidgetIntent: StatsWidgetIntent {
    static let title: LocalizedStringResource = "Price Options"
    static let description = IntentDescription("Choose the currency, the 24h change and the Lock Screen style.")

    @Parameter(title: "Currency", default: .app)
    var currency: WidgetCurrency

    @Parameter(title: "Show 24h Change", default: true)
    var showChange: Bool

    @Parameter(title: "Style", default: .bold)
    var style: LockStyle

    static var parameterSummary: some ParameterSummary {
        // The style only applies to the lock screen families (literal: the metadata
        // processor reads it at build time).
        When(widgetFamily: .oneOf, [.accessoryInline, .accessoryCircular, .accessoryRectangular]) {
            Summary { \.$currency; \.$showChange; \.$style }
        } otherwise: {
            Summary { \.$currency; \.$showChange }
        }
    }

    var currencyCode: String { currency.code }
}

/// The other lock screen widgets: only the style.
struct StyleWidgetIntent: StatsWidgetIntent {
    static let title: LocalizedStringResource = "Lock Screen Style"
    static let description = IntentDescription("Choose how the widget looks on the Lock Screen.")

    @Parameter(title: "Style", default: .bold)
    var style: LockStyle

    static var parameterSummary: some ParameterSummary {
        // The style only applies to the lock screen families (literal: the metadata
        // processor reads it at build time).
        When(widgetFamily: .oneOf, [.accessoryInline, .accessoryCircular, .accessoryRectangular]) {
            Summary { \.$style }
        } otherwise: {
            Summary()
        }
    }

    var currencyCode: String { AppGroup.preferredCurrency }
    var showChange: Bool { true }
}

struct IntentStatsProvider<Options: StatsWidgetIntent>: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StatsEntry {
        StatsTimeline.placeholder()
    }

    func snapshot(for configuration: Options, in context: Context) async -> StatsEntry {
        StatsTimeline.snapshotEntry(currency: configuration.currencyCode,
                                    showChange: configuration.showChange,
                                    style: configuration.style,
                                    isPreview: context.isPreview)
    }

    func timeline(for configuration: Options, in context: Context) async -> Timeline<StatsEntry> {
        await StatsTimeline.timeline(currency: configuration.currencyCode,
                                     showChange: configuration.showChange,
                                     style: configuration.style)
    }
}
