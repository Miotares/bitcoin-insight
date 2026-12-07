import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var network: NetworkStatsStore
    @EnvironmentObject var settings: SettingsManager
    @EnvironmentObject var router: AppRouter
    @State private var path: [DashboardRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                AnimatedBackgroundView()

                ScrollView {
                    VStack(spacing: Theme.Spacing.xxl) {
                        // Hero Price (box-less, typographic) — taps through to the price detail
                        NavigationLink(value: DashboardRoute.price) {
                            PriceHeroCard(
                                price: network.livePrice,
                                currency: settings.preferredCurrency
                            )
                            .padding(.horizontal, 20)
                        }
                        .buttonStyle(CardButtonStyle())

                        // Main Stats Grid
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: Theme.Spacing.md),
                                GridItem(.flexible(), spacing: Theme.Spacing.md)
                            ],
                            spacing: Theme.Spacing.md
                        ) {
                            BlockHeightStatCard(
                                value: network.blockHeight,
                                route: .block
                            )

                            StatCard(
                                title: "Mempool",
                                value: Formatters.formatAmount(network.mempool?.count ?? 0),
                                subtitle: "txs",
                                route: .mempool
                            )

                            StatCard(
                                title: "Difficulty",
                                value: Formatters.formatDifficulty(network.difficulty),
                                route: .difficulty
                            )

                            StatCard(
                                title: "Hashrate",
                                value: Formatters.formatHashrate(network.hashrate),
                                route: .hashrate
                            )
                        }
                        .padding(.horizontal, 20)

                        NavigationLink(value: DashboardRoute.fees) {
                            FeeRowView(fees: network.fees ?? .zero)
                                .padding(.horizontal, 20)
                        }
                        .buttonStyle(CardButtonStyle())

                        if let moscowTime = network.moscowTime(for: FiatCurrency.usd.code) {
                            NavigationLink(value: DashboardRoute.moscow) {
                                MoscowTimeWidget(moscowTime: Int(moscowTime))
                                    .padding(.horizontal, 20)
                            }
                            .buttonStyle(CardButtonStyle())
                        }

                        if network.blockHeight > 0 {
                            NavigationLink(value: DashboardRoute.supply) {
                                CirculatingSupplyWidget(
                                    supply: network.circulatingSupply,
                                    percent: network.supplyPercent
                                )
                                .padding(.horizontal, 20)
                            }
                            .buttonStyle(CardButtonStyle())
                        }

                        HalvingCard(
                            blocksRemaining: network.blockHeight > 0 ? network.blocksUntilHalving : 0,
                            progress: network.blockHeight > 0 ? network.halvingProgress : 0
                        )
                        .padding(.horizontal, 20)

                        LightningCard(
                            channels: network.lightning?.channelCount ?? 0,
                            nodes: network.lightning?.nodeCount ?? 0,
                            capacityBTC: network.lightning?.totalCapacityBTC ?? 0
                        )
                        .padding(.horizontal, 20)

                        if !network.feePercentiles.isEmpty {
                            FeeDistributionWidget(fees: network.feePercentiles, feeThresholds: network.fees ?? .zero)
                                .padding(.horizontal, 20)
                        }

                        Spacer(minLength: Theme.Spacing.xl)
                    }
                    .padding(.top, Theme.Spacing.sm)
                }
                .scrollContentBackground(.hidden)
                .navigationTitle("Dashboard")
                .refreshable {
                    Haptics.trigger(.light)
                    await network.refresh()
                }
            }
            .navigationDestination(for: DashboardRoute.self) { route in
                destination(for: route)
            }
            .onChange(of: settings.preferredCurrency) { _, _ in
                Haptics.trigger(.light)
                Task { await network.refresh() }
            }
        }
        // Consume a widget deep-link the moment it arrives or the Dashboard appears.
        .onAppear { consumePendingDashboardRoute() }
        .onChange(of: router.pendingDashboardRoute) { _, _ in
            consumePendingDashboardRoute()
        }
    }

    /// The detail screen for a Dashboard route — the single source of truth shared by
    /// in-app card taps (NavigationLink(value:)) and widget deep-links.
    @ViewBuilder
    private func destination(for route: DashboardRoute) -> some View {
        switch route {
        case .price:      PriceDetailView()
        case .block:      BlockHeightDetailView()
        case .mempool:    MempoolDetailView()
        case .difficulty: DifficultyDetailView()
        case .hashrate:   HashrateDetailView()
        case .fees:       FeesDetailView()
        case .moscow:     MoscowTimeDetailView()
        case .supply:     CirculatingSupplyDetailView()
        case .halving:    HalvingDetailView()
        case .lightning:  LightningDetailView()
        }
    }

    /// Push a deep-link route handed over from a widget, then clear it. Replaces the
    /// stack so Back returns to the Dashboard root and repeat taps don't pile up.
    private func consumePendingDashboardRoute() {
        guard let route = router.pendingDashboardRoute else { return }
        router.pendingDashboardRoute = nil
        path = [route]
    }
}

// MARK: - Shared

/// Small uppercase, tracked section label (the app's only "header" treatment).
struct SectionLabel: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text)
            .textCase(.uppercase)
            .font(.caption).fontWeight(.semibold).tracking(0.8)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

private struct CardChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
    }
}

// MARK: - Hero

struct PriceHeroCard: View {
    let price: Double
    let currency: String
    /// Briefly green / red after the price ticks up / down, then back to primary.
    @State private var changeColor: Color = .primary

    var body: some View {
        HStack(alignment: .bottom, spacing: Theme.Spacing.md) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "BTC / \(currency.uppercased())")
                    .font(.caption).fontWeight(.semibold).tracking(0.8)
                    .foregroundStyle(.secondary)

                Text(Formatters.formatCurrency(value: price, currencyCode: currency))
                    .font(.system(size: 46, weight: .bold, design: .rounded))
                    .foregroundStyle(changeColor)
                    .minimumScaleFactor(0.5).lineLimit(1)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: price)
                    .onChange(of: price) { oldPrice, newPrice in
                        Haptics.trigger(.medium)
                        flashChange(from: oldPrice, to: newPrice)
                    }
            }

            Spacer(minLength: Theme.Spacing.md)

            // Minimal, non-interactive 24h sparkline — green if up, red if down.
            // Small trailing inset so its right edge sits a touch inside the cards
            // below, instead of looking like it overshoots the content edge.
            PriceSparkline(currency: currency)
                .frame(width: 92, height: 44)
                .padding(.bottom, 6)
                .padding(.trailing, Theme.Spacing.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Make the WHOLE hero (incl. the spacer + sparkline) one tap target, so a
        // tap anywhere — not just on the price text — opens the detail view.
        .contentShape(Rectangle())
    }
}

extension PriceHeroCard {
    private func flashChange(from oldPrice: Double, to newPrice: Double) {
        // No flash for the first price after launch or a currency switch.
        guard oldPrice > 0, newPrice != oldPrice else { return }
        changeColor = newPrice > oldPrice ? Theme.Accent.up : Theme.Accent.down
        Task {
            try? await Task.sleep(for: .seconds(0.8))
            withAnimation(.easeIn(duration: 0.4)) { changeColor = .primary }
        }
    }
}

// MARK: - Stat tiles (flat)

struct StatCard: View {
    let title: LocalizedStringKey
    let value: String
    var subtitle: LocalizedStringKey? = nil
    let route: DashboardRoute

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack {
                    SectionLabel(title)
                    Spacer()
                    CardChevron()
                }
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .font(.cardValue)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: value)
                        .onChange(of: value) { _, _ in Haptics.trigger() }
                    if let subtitle {
                        Text(subtitle).font(.unit).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(height: 96)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
        .buttonStyle(CardButtonStyle())
    }
}

struct BlockHeightStatCard: View {
    let value: Int
    let route: DashboardRoute
    @State private var showPlusOne = false
    @State private var previousValue: Int

    init(value: Int, route: DashboardRoute) {
        self.value = value
        self.route = route
        self._previousValue = State(initialValue: value)
    }

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                HStack {
                    SectionLabel("Block Height")
                    Spacer()
                    CardChevron()
                }
                Spacer(minLength: 0)
                ZStack(alignment: .leading) {
                    Text(Formatters.formatAmount(value))
                        .font(.cardValue)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .onChange(of: value) { _, _ in Haptics.notification(.success) }

                    if showPlusOne {
                        Text(verbatim: "+1")
                            .font(.caption).fontWeight(.bold)
                            .foregroundStyle(Theme.Accent.up)
                            .offset(x: 80, y: -15)
                            .transition(.asymmetric(
                                insertion: .scale.combined(with: .opacity).combined(with: .move(edge: .bottom)),
                                removal: .opacity.combined(with: .move(edge: .top))
                            ))
                    }
                }
            }
            .padding(Theme.Spacing.lg)
            .frame(height: 96)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
        .buttonStyle(CardButtonStyle())
        .onChange(of: value) { oldValue, newValue in
            // SwiftUI's two-parameter onChange delivers (old, new) — show the "+1"
            // rise only on a genuine block-height increase.
            if newValue > oldValue {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { showPlusOne = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    withAnimation { showPlusOne = false }
                }
            }
            previousValue = newValue
        }
    }
}

// MARK: - Fees

struct FeeRowView: View {
    let fees: RecommendedFees
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            HStack { SectionLabel("Network Fees"); Spacer(); CardChevron() }
            HStack(spacing: Theme.Spacing.lg) {
                FeeItem(title: "Low", value: fees.low, color: Theme.Accent.feeLow)
                FeeItem(title: "Medium", value: fees.medium, color: Theme.Accent.feeMid)
                FeeItem(title: "High", value: fees.high, color: Theme.Accent.feeHigh)
            }
        }
        .card()
    }
}

struct FeeItem: View {
    let title: LocalizedStringKey
    let value: Int
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            AnimatedFeeText(value: value, color: color)
            Text(verbatim: "sat/vB").font(.unit).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct AnimatedFeeText: View {
    let value: Int
    let color: Color
    @State private var direction: Int = 0

    var body: some View {
        Text(verbatim: "\(value)")
            .font(.system(.title3, design: .rounded).weight(.bold))
            .foregroundStyle(color)
            .id(value)
            .transition(.asymmetric(
                insertion: .move(edge: direction > 0 ? .bottom : .top).combined(with: .opacity),
                removal: .move(edge: direction > 0 ? .top : .bottom).combined(with: .opacity)
            ))
            .onChange(of: value) { newValue, oldValue in
                direction = newValue > oldValue ? 1 : -1
                Haptics.trigger()
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: value)
    }
}

// MARK: - Moscow Time

struct MoscowTimeWidget: View {
    let moscowTime: Int
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack {
                SectionLabel("Moscow Time")
                Spacer()
                CardChevron()
            }
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: Formatters.formatAmount(moscowTime))
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: moscowTime)
                    .onChange(of: moscowTime) { _, _ in Haptics.trigger() }
                Spacer()
                Text(verbatim: "sats / $").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

// MARK: - Circulating Supply

struct CirculatingSupplyWidget: View {
    let supply: Double
    let percent: Double
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack { SectionLabel("Circulating Supply"); Spacer(); CardChevron() }
            ProgressView(value: percent, total: 100)
                .tint(Theme.Accent.brand)
                .animation(.linear(duration: 1.0), value: percent)
            HStack {
                Text(Formatters.formatAmount(Int(supply)) + " BTC")
                    .font(.caption).fontWeight(.bold).contentTransition(.numericText())
                Spacer()
                Text(Formatters.formatPercent(percent))
                    .font(.caption).fontWeight(.bold)
                    .foregroundStyle(Theme.Accent.brand).contentTransition(.numericText())
            }
        }
        .card()
    }
}

// MARK: - Halving

struct HalvingCard: View {
    let blocksRemaining: Int
    let progress: Double
    var body: some View {
        NavigationLink(value: DashboardRoute.halving) {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                HStack { SectionLabel("Halving Countdown"); Spacer(); CardChevron() }
                ProgressView(value: progress)
                    .tint(Theme.Accent.brand)
                    .animation(.linear(duration: 1.0), value: progress)
                HStack {
                    Text("\(Formatters.formatAmount(blocksRemaining)) blocks left")
                        .font(.caption).fontWeight(.bold).contentTransition(.numericText())
                    Spacer()
                    Text(Formatters.formatPercent(progress * 100))
                        .font(.caption).fontWeight(.bold)
                        .foregroundStyle(Theme.Accent.brand).contentTransition(.numericText())
                }
            }
            .card()
        }
        .buttonStyle(CardButtonStyle())
    }
}

// MARK: - Lightning

struct LightningCard: View {
    let channels: Int
    let nodes: Int
    let capacityBTC: Double
    var body: some View {
        NavigationLink(value: DashboardRoute.lightning) {
            VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                HStack { SectionLabel("Lightning Network"); Spacer(); CardChevron() }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: Theme.Spacing.lg) {
                    LNStat(title: "Capacity", value: Formatters.formatLightningBTC(capacityBTC))
                    LNStat(title: "Nodes", value: Formatters.formatAmount(nodes))
                    LNStat(title: "Channels", value: Formatters.formatAmount(channels))
                }
            }
            .card()
        }
        .buttonStyle(CardButtonStyle())
    }
}

struct LNStat: View {
    let title: LocalizedStringKey
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(.subheadline, design: .rounded).weight(.semibold))
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Fee Distribution

struct FeeDistributionWidget: View {
    let fees: [Double]
    let feeThresholds: RecommendedFees

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            HStack {
                SectionLabel("Fee Distribution")
                Spacer()
                Text("Next Block").font(.caption).foregroundStyle(.secondary)
            }

            HStack(alignment: .bottom, spacing: Theme.Spacing.sm) {
                let labels = ["10%", "25%", "50%", "75%", "90%"]
                let maxFee = fees.last ?? 1.0
                ForEach(0..<fees.count, id: \.self) { index in
                    let fee = fees[index]
                    let barHeight = CGFloat(fee / maxFee) * 80.0
                    VStack(spacing: 6) {
                        Text(verbatim: "<\(Int(fee))")
                            .font(.system(.caption, design: .monospaced)).fontWeight(.bold)
                            .contentTransition(.numericText())
                        RoundedRectangle(cornerRadius: 4)
                            .fill(barColor(for: fee).opacity(0.25))
                            .frame(height: max(10, barHeight))
                            .animation(.spring, value: barHeight)
                        Text(labels[index]).font(.unit).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, Theme.Spacing.sm)

            Text(verbatim: "sat/vB").font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .card()
    }

    private func barColor(for fee: Double) -> Color {
        let f = Int(fee)
        if f <= feeThresholds.low { return Theme.Accent.feeLow }
        if f <= feeThresholds.medium { return Theme.Accent.feeMid }
        return Theme.Accent.feeHigh
    }
}
