//
//  AppGroup.swift
//  Shared (app + widget extension)
//
//  The App Group container shared by the app (writer: WidgetBridge) and the
//  widget extension (reader: AppGroupStore). Defined once so the suite name and
//  keys can't drift apart between the two targets.
//

import Foundation

nonisolated enum AppGroup {
    static let suiteName = "group.miotares.BitcoinWidgets"

    static var defaults: UserDefaults? { UserDefaults(suiteName: suiteName) }

    enum Key {
        static let isPremium = "widget.isPremium"
        static let preferredCurrency = "widget.preferredCurrency"
        static let cachedSnapshot = "widget.cachedSnapshot"
    }

    static var isPremium: Bool { defaults?.bool(forKey: Key.isPremium) ?? false }

    static var preferredCurrency: String {
        defaults?.string(forKey: Key.preferredCurrency) ?? FiatCurrency.fallback.code
    }
}
