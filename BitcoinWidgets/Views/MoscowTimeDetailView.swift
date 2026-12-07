//
//  MoscowTimeDetailView.swift
//  BitcoinWidgets
//
//  Opened by tapping the Moscow Time card on the Dashboard. Moscow Time is
//  defined as sats per 1 US dollar, so the hero and the chart always use USD,
//  whatever currency the user picked (same as the Dashboard card and widgets).
//  The grid below shows sats per unit of the user's currency and a few others.
//

import SwiftUI

struct MoscowTimeDetailView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var isScrubbingChart = false

    /// The preferred currency first (unless it is USD, which the hero already
    /// shows), then the reference currencies; four in total.
    private var gridCurrencies: [FiatCurrency] {
        let preferred = settings.currency
        let others = FiatCurrency.referenceOrder.filter { $0 != .usd && $0 != preferred }
        let candidates: [FiatCurrency] = preferred == .usd ? others : [preferred] + others
        return Array(candidates.prefix(4))
    }

    private func moscow(_ code: String) -> String {
        network.moscowTime(for: code).map { Formatters.formatAmount(Int($0.rounded())) } ?? "-"
    }

    var body: some View {
        DetailScreen(title: "Moscow Time", isScrubbing: isScrubbingChart) {
            DetailHero(caption: "Moscow Time", value: moscow(FiatCurrency.usd.code), subtitle: "sats / $", subtitleFont: .caption, size: 46)

            DetailStatGrid {
                ForEach(gridCurrencies) { currency in
                    DetailStatCard(verbatimTitle: "sats / \(currency.code)", value: moscow(currency.code))
                }
            }

            MoscowTimeChart(isScrubbing: $isScrubbingChart)
                .padding(.horizontal)
        }
    }
}
