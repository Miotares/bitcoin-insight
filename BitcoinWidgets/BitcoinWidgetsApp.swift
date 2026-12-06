//
//  BitcoinWidgetsApp.swift
//  BitcoinWidgets
//
//  Created by Merlin Kreuzkam on 04.10.25.
//

import SwiftUI

@main
struct BitcoinWidgetsApp: App {
    @StateObject private var settings = SettingsManager.shared
    @StateObject private var store = StoreManager()
    @StateObject private var router = AppRouter()
    @StateObject private var network = NetworkStatsStore.shared
    @StateObject private var session = WalletSession.shared
    @State private var showPaywall = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(settings)
                .environmentObject(store)
                .environmentObject(router)
                .environmentObject(network)
                .environmentObject(session)
                .preferredColorScheme(.dark)
                .sheet(isPresented: $showPaywall) {
                    PaywallView().environmentObject(store)
                }
                .task { network.startPolling() }
                .onOpenURL { url in
                    guard url.scheme == "bitcoininsight" else { return }
                    if url.host == "paywall" {
                        // Deep-link from a locked widget.
                        if !store.hasPremium { showPaywall = true }
                    } else if let route = url.host.flatMap(DashboardRoute.init(rawValue:)) {
                        // Deep-link from a single-metric widget to its detail view.
                        router.openDashboard(route)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    // Reconcile any late / sandbox / Ask-to-Buy transaction that
                    // landed while backgrounded — unlocks without a cold relaunch
                    // and re-asserts the App Group flag for the widgets on every
                    // foreground.
                    if phase == .active {
                        network.startPolling()
                        Task {
                            // Retry a failed product load so the paywall recovers
                            // if the IAP became available since launch.
                            if store.product == nil { await store.loadProduct() }
                            await store.refreshEntitlements()
                        }
                    } else {
                        // Re-blur balances on any foreground exit, re-lock only on a
                        // real background transition (the gate re-prompts on .active).
                        session.appLeftForeground(fullyBackgrounded: phase == .background)
                        if phase == .background {
                            network.stopPolling()
                            WalletManager.shared.flushPendingWrites()
                        }
                    }
                }
        }
    }
}
