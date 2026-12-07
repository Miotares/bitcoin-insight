//
//  DetailComponents.swift
//  BitcoinWidgets
//
//  Building blocks shared by every Dashboard detail screen: the page scaffold,
//  the big hero number, the two-column stat grid and the key/value list card.
//  Each detail view only composes these with its own data.
//

import SwiftUI

/// Background, scroll view, spacing and title of a detail screen. Scrolling is
/// disabled while `isScrubbing` so a chart drag can't be torn between scroll
/// and selection.
struct DetailScreen<Content: View>: View {
    let title: LocalizedStringKey
    var isScrubbing: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            AnimatedBackgroundView()

            ScrollView {
                VStack(spacing: 24) {
                    content()
                }
                .padding(.bottom, 40)
            }
            .scrollContentBackground(.hidden)
            .scrollDisabled(isScrubbing)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// The big number at the top of a detail screen.
struct DetailHero: View {
    let caption: LocalizedStringKey
    let value: String
    var unit: String? = nil
    var subtitle: String? = nil
    var subtitleFont: Font = .subheadline
    var size: CGFloat = 52
    var color: Color = .primary

    var body: some View {
        VStack(spacing: 8) {
            Text(caption)
                .textCase(.uppercase)
                .font(.caption)
                .fontWeight(.bold)
                .foregroundStyle(.secondary)
                .tracking(2)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value)
                    .font(.system(size: size, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: value)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                if let unit {
                    Text(unit)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)

            if let subtitle {
                Text(subtitle)
                    .font(subtitleFont)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 40)
    }
}

/// Two-column grid of `DetailStatCard`s.
struct DetailStatGrid<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
            content()
        }
        .padding(.horizontal)
    }
}

/// A card of "label ... value" rows separated by dividers.
struct DetailList: View {
    struct Row {
        let label: LocalizedStringKey
        let value: String
    }

    let rows: [Row]
    var monospacedDigits = false

    init(_ rows: [(LocalizedStringKey, String)], monospacedDigits: Bool = false) {
        self.rows = rows.map { Row(label: $0.0, value: $0.1) }
        self.monospacedDigits = monospacedDigits
    }

    var body: some View {
        VStack(spacing: 0) {
            // Rows are a fixed, ordered list per screen, so the index is a stable id.
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Divider() }
                HStack {
                    Text(row.label)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(row.value)
                        .fontWeight(.bold)
                        .font(monospacedDigits ? .body.monospacedDigit() : .body)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: row.value)
                }
                .padding()
            }
        }
        .cardSurface()
        .padding(.horizontal)
    }
}

/// Spinner or error with retry while a detail screen has no data yet.
struct DetailPlaceholder: View {
    let error: String?
    let retry: () -> Void

    var body: some View {
        if let error {
            ErrorState(message: error, retry: retry)
        } else {
            ProgressView()
                .scaleEffect(1.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 100)
        }
    }
}
