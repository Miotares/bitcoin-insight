//
//  HTTPClient.swift
//  Shared (app + widget extension)
//
//  The one place that turns a URLRequest into checked data: non-2xx answers
//  become `HTTPError.status` instead of being fed to the JSON decoder (which used
//  to surface as a confusing "data couldn't be read" or, with `try?`, as silence).
//

import Foundation

nonisolated enum HTTPError: Error, LocalizedError, Equatable {
    case invalidResponse
    case status(Int, body: String)

    var statusCode: Int? {
        if case .status(let code, _) = self { return code }
        return nil
    }

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return String(localized: "The server sent an invalid response.")
        case .status(let code, let body): return String(localized: "Server error \(code): \(String(body.prefix(200)))")
        }
    }
}

nonisolated enum HTTPClient {
    /// Fetches `request` and returns the body of a 2xx response.
    static func data(_ request: URLRequest, session: URLSession = .shared) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw HTTPError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw HTTPError.status(http.statusCode, body: String(decoding: data.prefix(500), as: UTF8.self))
        }
        return data
    }

    static func data(from url: URL, timeout: TimeInterval = 15, session: URLSession = .shared) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        return try await data(request, session: session)
    }

    static func decode<T: Decodable>(_ request: URLRequest, as type: T.Type = T.self) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await data(request))
    }

    static func decode<T: Decodable>(from url: URL, as type: T.Type = T.self, timeout: TimeInterval = 15) async throws -> T {
        try JSONDecoder().decode(T.self, from: try await data(from: url, timeout: timeout))
    }
}
