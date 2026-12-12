//
//  PriceWidgetIntent.swift
//  InsightWidgets
//
//  Options of the two price widgets (Bitcoin Price, Price Chart): currency per
//  widget and the 24h change. Defaults keep the old behaviour, so widgets placed
//  before these options existed keep working unchanged.
//
//  Testing on an iOS 26 simulator: an ad-hoc signed build never receives the
//  chosen currency (linkd rejects the extension, "requiresValidBundle"), so the
//  widget falls back to the defaults. Sign the build with a team identity, or use
//  an iOS 27 simulator or a device.
//

import AppIntents
import WidgetKit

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

struct PriceWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Price Options"
    static let description = IntentDescription("Choose the currency and whether to show the 24h change.")

    @Parameter(title: "Currency", default: .app)
    var currency: WidgetCurrency

    @Parameter(title: "Show 24h Change", default: true)
    var showChange: Bool
}

struct PriceProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StatsEntry {
        StatsTimeline.placeholder()
    }

    func snapshot(for configuration: PriceWidgetIntent, in context: Context) async -> StatsEntry {
        StatsTimeline.snapshotEntry(currency: configuration.currency.code,
                                    showChange: configuration.showChange,
                                    isPreview: context.isPreview)
    }

    func timeline(for configuration: PriceWidgetIntent, in context: Context) async -> Timeline<StatsEntry> {
        await StatsTimeline.timeline(currency: configuration.currency.code,
                                     showChange: configuration.showChange)
    }
}
