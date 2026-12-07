//
//  MoscowTimeDetailView.swift
//  BitcoinWidgets
//
//  Opened by tapping the Moscow Time card on the Dashboard. Shows the current
//  Moscow Time (sats per 1 unit of the preferred fiat), the same for a few other
//  currencies (all from NetworkStatsStore) and the historical Moscow-Time chart.
//

import SwiftUI

struct MoscowTimeDetailView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    private var gridCurrencies: [FiatCurrency] {
        Array(FiatCurrency.referenceOrder.filter { $0 != settings.currency }.prefix(4))
    }

    private func moscow(_ code: String) -> String {
        network.moscowTime(for: code).map { Formatters.formatAmount(Int($0.rounded())) } ?? "-"
    }

    var body: some View {
        let code = settings.currency.code
        DetailScreen(title: "Moscow Time", isScrubbing: isScrubbingChart) {
            DetailHero(caption: "Moscow Time", value: moscow(code), subtitle: "sats / 1 \(code)", subtitleFont: .caption, size: 46)

            DetailStatGrid {
                ForEach(gridCurrencies) { currency in
                    DetailStatCard(verbatimTitle: "sats / \(currency.code)", value: moscow(currency.code))
                }
            }

            MoscowTimeChart(currency: code, isScrubbing: $isScrubbingChart)
                .padding(.horizontal)
        }
    }
}
