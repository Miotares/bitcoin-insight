//
//  WidgetBridge.swift
//  BitcoinWidgets
//
//  App-side writer for the App Group the widgets read (suite + keys live in
//  Shared/AppGroup.swift). Currency is mirrored by SettingsManager; the premium
//  flag by StoreManager. Each write reloads widgets.
//

import Foundation
import WidgetKit

enum WidgetBridge {
    /// The last mirrored premium state. The App Group container persists to disk
    /// and survives app restarts, so this is the durable on-device source of
    /// truth StoreManager seeds from at launch (see StoreManager.init).
    static var isPremium: Bool { AppGroup.isPremium }

    static func setCurrency(_ currency: String) {
        AppGroup.defaults?.set(currency, forKey: AppGroup.Key.preferredCurrency)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func setPremium(_ isPremium: Bool) {
        AppGroup.defaults?.set(isPremium, forKey: AppGroup.Key.isPremium)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
