//
//  SettingsManager.swift
//  BitcoinWidgets
//
//  Persisted user preferences (UserDefaults). Session-only state such as the
//  wallet lock and the balance reveal lives in WalletSession; live network data
//  lives in NetworkStatsStore.
//

import SwiftUI
import Combine

final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    private enum Key {
        static let preferredCurrency = "preferredCurrency"
        static let hapticsEnabled = "hapticsEnabled"
        static let showWalletTab = "showWalletTab"
        static let showExploreTab = "showExploreTab"
        static let gapLimit = "gapLimit"
        static let hideBalances = "hideBalances"
        static let requireWalletAuth = "requireWalletAuth"
    }

    private let defaults: UserDefaults

    /// ISO code of the display currency (see FiatCurrency). Mirrored to the widgets.
    @Published var preferredCurrency: String {
        didSet {
            defaults.set(preferredCurrency, forKey: Key.preferredCurrency)
            WidgetBridge.setCurrency(preferredCurrency)
        }
    }

    @Published var hapticsEnabled: Bool { didSet { defaults.set(hapticsEnabled, forKey: Key.hapticsEnabled) } }
    @Published var showWalletTab: Bool { didSet { defaults.set(showWalletTab, forKey: Key.showWalletTab) } }
    @Published var showExploreTab: Bool { didSet { defaults.set(showExploreTab, forKey: Key.showExploreTab) } }
    @Published var gapLimit: Int { didSet { defaults.set(gapLimit, forKey: Key.gapLimit) } }

    /// Privacy: when on, private wallet amounts (BTC + fiat) are blurred and start
    /// hidden on every app launch. The user taps a balance to reveal them.
    @Published var hideBalances: Bool { didSet { defaults.set(hideBalances, forKey: Key.hideBalances) } }

    /// Privacy: when on, the Wallet tab is gated behind biometric / passcode auth.
    /// Only the Wallet tab is protected — every other tab stays open.
    @Published var requireWalletAuth: Bool { didSet { defaults.set(requireWalletAuth, forKey: Key.requireWalletAuth) } }

    /// The preferred currency as a typed value (USD for an unknown stored code).
    var currency: FiatCurrency { FiatCurrency.resolve(preferredCurrency) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferredCurrency = defaults.string(forKey: Key.preferredCurrency) ?? FiatCurrency.fallback.code
        hapticsEnabled = defaults.bool(forKey: Key.hapticsEnabled)
        showWalletTab = defaults.object(forKey: Key.showWalletTab) as? Bool ?? true
        showExploreTab = defaults.object(forKey: Key.showExploreTab) as? Bool ?? true
        gapLimit = defaults.object(forKey: Key.gapLimit) as? Int ?? 20
        hideBalances = defaults.bool(forKey: Key.hideBalances)
        requireWalletAuth = defaults.bool(forKey: Key.requireWalletAuth)
        WidgetBridge.setCurrency(preferredCurrency)   // mirror currency to widgets at launch
    }
}
