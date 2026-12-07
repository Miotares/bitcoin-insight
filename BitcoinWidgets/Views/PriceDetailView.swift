//
//  PriceDetailView.swift
//  BitcoinWidgets
//
//  Opened by tapping the price hero on the Dashboard. Shows the live price in
//  the preferred currency, a quick multi-currency reference grid (all from
//  NetworkStatsStore) and the historical price chart.
//

import SwiftUI

struct PriceDetailView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    /// Four reference currencies other than the preferred one.
    private var gridCurrencies: [FiatCurrency] {
        Array(FiatCurrency.referenceOrder.filter { $0 != settings.currency }.prefix(4))
    }

    var body: some View {
        let code = settings.currency.code
        DetailScreen(title: "Price", isScrubbing: isScrubbingChart) {
            DetailHero(
                caption: "BTC / \(code)",
                value: Formatters.formatCurrency(value: network.displayPrice(for: code), currencyCode: code),
                size: 46
            )

            DetailStatGrid {
                ForEach(gridCurrencies) { currency in
                    let price = network.displayPrice(for: currency.code)
                    DetailStatCard(
                        verbatimTitle: currency.code,
                        value: price > 0 ? Formatters.formatCurrency(value: price, currencyCode: currency.code) : "-"
                    )
                }
            }

            PriceChart(currency: code, isScrubbing: $isScrubbingChart)
                .padding(.horizontal)
        }
    }
}
