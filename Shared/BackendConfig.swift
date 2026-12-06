//
//  BackendConfig.swift
//  Shared (app + widget extension)
//
//  Supabase project used for the widget feed, price history and fee history.
//  The publishable key is meant to ship in clients: every table is read-only
//  for it via RLS, and all writers run server-side.
//

import Foundation

nonisolated enum BackendConfig {
    static let supabaseURL = URL(string: "https://hyyagnnsjbpsehriyafn.supabase.co")!
    static let publishableKey = "sb_publishable_FEEoI6sfC_EZ1oLP2E0IJQ_Yftfzrk9"

    /// `GET {supabase}/rest/v1/{pathAndQuery}`, e.g. "network_stats?select=payload&id=eq.1".
    static func restURL(_ pathAndQuery: String) -> URL? {
        URL(string: supabaseURL.absoluteString + "/rest/v1/" + pathAndQuery)
    }

    /// `{supabase}/rest/v1/rpc/{function}`.
    static func rpcURL(_ function: String) -> URL {
        supabaseURL.appendingPathComponent("rest/v1/rpc/\(function)")
    }

    /// A request carrying the publishable key headers PostgREST expects.
    static func request(_ url: URL, timeout: TimeInterval = 10) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(publishableKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = timeout
        return request
    }
}
