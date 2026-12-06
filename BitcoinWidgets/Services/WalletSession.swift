//
//  WalletSession.swift
//  BitcoinWidgets
//
//  Session-only privacy state for the Wallet tab. Never persisted: every launch
//  starts locked and blurred, and BitcoinWidgetsApp resets both when the app
//  leaves the foreground (so the app-switcher snapshot is blurred too).
//

import SwiftUI
import Combine

final class WalletSession: ObservableObject {
    static let shared = WalletSession()

    /// True once the owner has authenticated this foreground session.
    @Published var isWalletUnlocked = false
    /// The user tapped a balance to reveal amounts this session.
    @Published var balancesRevealed = false

    private let settings: SettingsManager
    private var cancellables = Set<AnyCancellable>()

    init(settings: SettingsManager = .shared) {
        self.settings = settings
        // Turning a privacy setting on takes effect immediately: re-blur / re-lock.
        settings.$hideBalances
            .filter { $0 }
            .sink { [weak self] _ in self?.balancesRevealed = false }
            .store(in: &cancellables)
        settings.$requireWalletAuth
            .filter { $0 }
            .sink { [weak self] _ in self?.isWalletUnlocked = false }
            .store(in: &cancellables)
    }

    /// Private wallet amounts should be blurred right now.
    var balancesHidden: Bool { settings.hideBalances && !balancesRevealed }

    /// The Wallet tab should show its lock screen right now.
    var walletLocked: Bool { settings.requireWalletAuth && !isWalletUnlocked }

    /// App left the foreground. `fullyBackgrounded` is false for transient
    /// `.inactive` (Control Center, the Face ID sheet, a call), which must not
    /// force a re-auth.
    func appLeftForeground(fullyBackgrounded: Bool) {
        balancesRevealed = false
        if fullyBackgrounded { isWalletUnlocked = false }
    }
}
