//
//  Formatters.swift
//  BitcoinWidgets
//
//  Created by Merlin Kreuzkam on 04.10.25.
//

import Foundation

// All number helpers follow the device locale (grouping and decimal separators), like the
// currency amounts: 1,234.5 BTC in en_US, 1.234,5 BTC in de_DE. They use FormatStyle, which
// caches its formatters, so they are cheap to call from chart labels and scrubbing.
enum Formatters {
    
    /// Fiat amount with the app's symbol convention (FiatCurrency.formatSymbol:
    /// the ISO code where a symbol would be ambiguous). Formatters are cached per
    /// currency + precision, since this runs on every scrub tick of the price chart.
    static func formatCurrency(value: Double, currencyCode: String, fractionDigits: Int = 2) -> String {
        currencyFormatter(code: currencyCode.uppercased(), fractionDigits: fractionDigits)
            .string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private static var currencyFormatters: [String: NumberFormatter] = [:]

    private static func currencyFormatter(code: String, fractionDigits: Int) -> NumberFormatter {
        let key = "\(code)/\(fractionDigits)/\(Locale.current.identifier)"
        if let cached = currencyFormatters[key] { return cached }
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.currencySymbol = FiatCurrency(code: code)?.formatSymbol ?? code
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        currencyFormatters[key] = formatter
        return formatter
    }

    /// Decimal with a fixed number of fraction digits in the device locale:
    /// 1,234.57 in en_US, 1.234,57 in de_DE. Use this instead of `String(format: "%.2f")`,
    /// which always writes a "." decimal point and no grouping.
    nonisolated static func formatDecimal(_ value: Double, fractionDigits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)))
    }

    nonisolated static func formatAmount(_ value: Int) -> String {
        value.formatted(.number)
    }
    
    static func formatSats(_ value: Int) -> String {
        return formatAmount(value) + " sats"
    }
    
    static func formatBTC(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2...8))) + " BTC"
    }
    
    static func formatLightningBTC(_ value: Double) -> String {
        formatDecimal(value, fractionDigits: 2) + " BTC"
    }
    
    nonisolated static func formatHashrate(_ hashrate: Double) -> String {
        let units = ["H/s", "KH/s", "MH/s", "GH/s", "TH/s", "PH/s", "EH/s", "ZH/s"]
        var value = hashrate
        var unitIndex = 0
        while value >= 1000 && unitIndex < units.count - 1 {
            value /= 1000
            unitIndex += 1
        }
        return "\(formatDecimal(value, fractionDigits: 2)) \(units[unitIndex])"
    }
    
    nonisolated static func formatDifficulty(_ difficulty: Double) -> String {
        if difficulty >= 1_000_000_000_000 {
            return formatDecimal(difficulty / 1_000_000_000_000, fractionDigits: 2) + " T"
        } else if difficulty >= 1_000_000_000 {
            return formatDecimal(difficulty / 1_000_000_000, fractionDigits: 2) + " G"
        } else if difficulty >= 1_000_000 {
            return formatDecimal(difficulty / 1_000_000, fractionDigits: 2) + " M"
        } else {
            return formatAmount(Int(difficulty))
        }
    }
    
    static func formatBytesToMB(_ bytes: Int) -> String {
        formatDecimal(Double(bytes) / 1_000_000.0, fractionDigits: 2)
    }
    
    static func formatVMB(_ vbytes: Int) -> String {
        formatDecimal(Double(vbytes) / 1_000_000.0, fractionDigits: 2)
    }
    
    /// "94.65%" in en_US, "94,65%" in de_DE. Keeps the bare "%" suffix used across the app.
    static func formatPercent(_ value: Double, fractionDigits: Int = 2) -> String {
        formatDecimal(value, fractionDigits: fractionDigits) + "%"
    }
    
    static func formatDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}
