//
//  BlockHeightDetailView.swift
//  BitcoinWidgets
//
//  The newest block in detail. Reloads whenever NetworkStatsStore sees a new
//  tip, so there is no timer of its own (and nothing runs while it's off screen
//  except on an actual new block).
//

import SwiftUI

struct BlockHeightDetailView: View {
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var network: NetworkStatsStore
    @State private var block: BlockData?
    @State private var blockHash: String?
    @State private var errorMessage: String?

    var body: some View {
        DetailScreen(title: "") {
            if let block {
                content(block)
            } else {
                DetailPlaceholder(error: errorMessage) { Task { await loadLatestBlock() } }
            }
        }
        .task(id: network.blockHeight) { await loadLatestBlock() }
    }

    @ViewBuilder
    private func content(_ block: BlockData) -> some View {
        DetailHero(
            caption: "Block Height",
            value: "\(block.height)",
            subtitle: block.date.formatted(date: .long, time: .standard)
        )

        DetailStatGrid {
            DetailStatCard(title: "Transactions", value: Formatters.formatAmount(block.txCount), haptics: false)
            DetailStatCard(title: "Size", value: Formatters.formatBytesToMB(block.size) + " MB", haptics: false)
            DetailStatCard(title: "Weight", value: Formatters.formatBytesToMB(block.weight) + " MWU", haptics: false)
            DetailStatCard(title: "Difficulty", value: Formatters.formatDifficulty(block.difficulty), haptics: false)
        }

        DetailList(rows(for: block), monospacedDigits: true)

        // Cross-link into the Explore tab's full block view, only when Explore is enabled.
        if settings.showExploreTab {
            Button {
                if let blockHash { router.openInExplorer(.block(hash: blockHash)) }
            } label: {
                HStack {
                    Image(systemName: "cube.transparent")
                    Text("See in Explorer").fontWeight(.semibold)
                    Spacer()
                    Image(systemName: "arrow.up.right")
                }
                .foregroundStyle(Color.bitcoinOrange)
                .padding()
                .frame(maxWidth: .infinity)
                .cardSurface()
            }
            .buttonStyle(CardButtonStyle())
            .padding(.horizontal)
            .disabled(blockHash == nil)
        }
    }

    private func rows(for block: BlockData) -> [(LocalizedStringKey, String)] {
        var rows: [(LocalizedStringKey, String)] = []
        if let pool = block.pool { rows.append(("Mined by", pool)) }
        rows.append(("Block Reward", Formatters.formatBTC(block.rewardBTC)))
        rows.append(("Total Volume", Formatters.formatLightningBTC(block.totalOutBTC)))
        rows.append(("Total Fees", Formatters.formatBTC(block.totalFeesBTC)))
        rows.append(("Avg Fee", Formatters.formatSats(block.averageFeeSats)))
        // mempool's extras.medianFee is a fee RATE (sat/vB), as Explore shows it.
        if let median = block.medianFeeRateText { rows.append(("Median Fee", median)) }
        rows.append(("Fee to Subsidy Ratio", Formatters.formatPercent(block.feeToSubsidyPercent)))
        return rows
    }

    private func loadLatestBlock() async {
        do {
            guard let latest = try await MempoolAPI.recentBlocks().first else { return }
            let detailed = try await MempoolAPI.block(hash: latest.id)
            block = detailed
            blockHash = latest.id
            errorMessage = nil
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }
}
