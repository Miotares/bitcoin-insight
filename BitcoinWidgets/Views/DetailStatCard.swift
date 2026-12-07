//
//  DetailStatCard.swift
//  BitcoinWidgets
//
//  Small titled value tile used in the detail screens' stat grids.
//

import SwiftUI

struct DetailStatCard: View {
    let title: Text
    let value: String
    /// Tick haptic when the value changes (off for static values like a block's stats).
    var haptics = true

    /// Localized title (a string-catalog key).
    init(title: LocalizedStringKey, value: String, haptics: Bool = true) {
        self.title = Text(title)
        self.value = value
        self.haptics = haptics
    }

    /// Title shown as-is, e.g. a currency code.
    init(verbatimTitle: String, value: String, haptics: Bool = true) {
        self.title = Text(verbatim: verbatimTitle)
        self.value = value
        self.haptics = haptics
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            title
                .font(.cardLabel)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.headline)
                .fontWeight(.bold)
                .minimumScaleFactor(0.8)
                .lineLimit(1)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
                .onChange(of: value) { _, _ in
                    if haptics { Haptics.trigger() }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: Theme.Spacing.lg)
    }
}
