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
struct Formatters {
    
    static func formatCurrency(value: Double, currencyCode: String, fractionDigits: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = currencyCode
        formatter.maximumFractionDigits = fractionDigits
        formatter.minimumFractionDigits = fractionDigits
        
        // Custom symbol logic based on user requirements
        switch currencyCode {
        case "USD":
            formatter.currencySymbol = "$"
        case "EUR":
            formatter.currencySymbol = "€"
        case "GBP":
            formatter.currencySymbol = "£"
        case "JPY":
            formatter.currencySymbol = "JPY" // Ambiguous ¥
        case "CNY":
            formatter.currencySymbol = "CNY" // Ambiguous ¥
        case "SEK":
            formatter.currencySymbol = "SEK" // Ambiguous kr
        case "CAD":
            formatter.currencySymbol = "CAD" // Ambiguous $
        case "AUD":
            formatter.currencySymbol = "AUD" // Ambiguous $
        case "HKD":
            formatter.currencySymbol = "HKD" // Ambiguous $
        case "CHF":
            formatter.currencySymbol = "CHF" // Standard
        case "BRL":
            formatter.currencySymbol = "R$"
        case "INR":
            formatter.currencySymbol = "₹"
        case "MXN":
            formatter.currencySymbol = "MXN" // Ambiguous $
        case "KRW":
            formatter.currencySymbol = "₩"
        case "THB":
            formatter.currencySymbol = "฿"
        case "IDR":
            formatter.currencySymbol = "Rp"
        case "TRY":
            formatter.currencySymbol = "₺"
        case "CZK":
            formatter.currencySymbol = "Kč"
        case "PLN":
            formatter.currencySymbol = "zł"
        default:
            // Fallback to ticker if not explicitly handled but potentially ambiguous,
            // or let system decide. For now, let's default to the ticker for safety 
            // if it's one of the other dollar/crown variants, but for unknown ones
            // we might want to stick to the code or symbol.
            // Given the limited list in Settings, the above covers all.
            // But to be safe for "Bei doppelten, dann der jeweilige Ticker":
            formatter.currencySymbol = currencyCode
        }
        
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
    
    /// Decimal with a fixed number of fraction digits in the device locale:
    /// 1,234.57 in en_US, 1.234,57 in de_DE. Use this instead of `String(format: "%.2f")`,
    /// which always writes a "." decimal point and no grouping.
    static func formatDecimal(_ value: Double, fractionDigits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)))
    }

    static func formatAmount(_ value: Int) -> String {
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
    
    static func formatHashrate(_ hashrate: Double) -> String {
        let units = ["H/s", "KH/s", "MH/s", "GH/s", "TH/s", "PH/s", "EH/s", "ZH/s"]
        var value = hashrate
        var unitIndex = 0
        while value >= 1000 && unitIndex < units.count - 1 {
            value /= 1000
            unitIndex += 1
        }
        return "\(formatDecimal(value, fractionDigits: 2)) \(units[unitIndex])"
    }
    
    static func formatDifficulty(_ difficulty: Double) -> String {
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
    
    static func formatDate(_ timestamp: Double) -> String {
        let date = Date(timeIntervalSince1970: timestamp)
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
