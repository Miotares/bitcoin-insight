//
//  AppGroupStore.swift
//  InsightWidgets
//
//  Widget-side access to the App Group (suite + keys live in Shared/AppGroup.swift).
//  The app writes the premium flag + preferred currency (see WidgetBridge); the
//  widget reads them and caches its last good snapshot here.
//

import Foundation

enum AppGroupStore {
    static var isPremium: Bool { AppGroup.isPremium }

    static var preferredCurrency: String { AppGroup.preferredCurrency }

    static func loadCachedSnapshot() -> NetworkSnapshot? {
        guard let data = AppGroup.defaults?.data(forKey: AppGroup.Key.cachedSnapshot),
              let snapshot = try? JSONDecoder().decode(NetworkSnapshot.self, from: data) else { return nil }
        // Discard a pre-expansion cache (saved when the backend served only the 7
        // mempool currencies). Without this, after an app upgrade a widget set to one
        // of the 12 newer currencies would fall back to the USD value (price(for:))
        // and render it under the wrong code (e.g. "R$63,922") until the first fresh
        // fetch. A non-mempool key like THB is present only in the full 19-key payload.
        guard snapshot.prices[FiatCurrency.thb.code] != nil else { return nil }
        return snapshot
    }

    static func saveCachedSnapshot(_ snapshot: NetworkSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        AppGroup.defaults?.set(data, forKey: AppGroup.Key.cachedSnapshot)
    }
}
