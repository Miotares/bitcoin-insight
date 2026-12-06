//
//  FiatCurrency.swift
//  Shared (app + widget extension)
//
//  The single list of fiat currencies the app offers. Settings picker, price
//  grids, symbol formatting and the "which prices does mempool serve" split all
//  read from here. The preference itself is still stored as the ISO code string
//  (UserDefaults + App Group), so existing installs keep their choice.
//
//  Backend note: the same 19 codes also appear in the Supabase price_history
//  columns, refresh_network_stats() and the backfill Edge Function.
//

import Foundation

nonisolated enum FiatCurrency: String, CaseIterable, Identifiable, Codable, Sendable {
    case usd = "USD", eur = "EUR", gbp = "GBP", jpy = "JPY", chf = "CHF"
    case aud = "AUD", cad = "CAD", cny = "CNY", hkd = "HKD", sek = "SEK"
    case brl = "BRL", inr = "INR", mxn = "MXN", krw = "KRW", thb = "THB"
    case idr = "IDR", turkishLira = "TRY", czk = "CZK", pln = "PLN"

    static let fallback: FiatCurrency = .usd

    /// Case-insensitive lookup from a stored ISO code.
    init?(code: String) { self.init(rawValue: code.uppercased()) }

    /// Like `init(code:)`, but falls back to USD for unknown or empty codes.
    static func resolve(_ code: String) -> FiatCurrency { FiatCurrency(code: code) ?? fallback }

    var id: String { rawValue }
    var code: String { rawValue }

    /// Lowercased code: CoinGecko `vs_currency` and Supabase price_history column.
    var apiKey: String { rawValue.lowercased() }

    /// Symbol used when formatting amounts. Currencies whose usual symbol is
    /// ambiguous ($, ¥, kr) are written with their ISO code instead.
    var formatSymbol: String {
        switch self {
        case .usd: return "$"
        case .eur: return "€"
        case .gbp: return "£"
        case .brl: return "R$"
        case .inr: return "₹"
        case .krw: return "₩"
        case .thb: return "฿"
        case .idr: return "Rp"
        case .turkishLira: return "₺"
        case .czk: return "Kč"
        case .pln: return "zł"
        case .jpy, .chf, .aud, .cad, .cny, .hkd, .sek, .mxn: return rawValue
        }
    }

    /// Label in the Settings picker, e.g. "USD ($)".
    var pickerLabel: String {
        let symbol: String
        switch self {
        case .jpy, .cny: symbol = "¥"
        case .chf: symbol = "Fr"
        case .aud, .cad, .hkd: symbol = "$"
        case .sek: symbol = "kr"
        case .mxn: symbol = "Mex$"
        default: symbol = formatSymbol
        }
        return "\(rawValue) (\(symbol))"
    }

    /// mempool.space `/api/v1/prices` serves only these; the rest are derived from
    /// the live USD price and the latest daily FX ratio in price_history.
    var servedByMempool: Bool {
        switch self {
        case .usd, .eur, .gbp, .cad, .chf, .aud, .jpy: return true
        default: return false
        }
    }

    /// Order for the "other currencies" grids: liquid majors first, so the first
    /// few always have a live price.
    static let referenceOrder: [FiatCurrency] = [
        .usd, .eur, .gbp, .chf, .jpy, .cad, .aud,
        .brl, .inr, .mxn, .krw, .thb, .idr, .turkishLira, .czk, .pln,
    ]
}
