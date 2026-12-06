//
//  DetailStatCard.swift
//  BitcoinWidgets
//
//  Small titled value tile used in the detail screens' stat grids.
//

import SwiftUI

struct DetailStatCard: View {
    let title: String
    let value: String
    /// Tick haptic when the value changes (off for static values like a block's stats).
    var haptics = true

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(title)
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
