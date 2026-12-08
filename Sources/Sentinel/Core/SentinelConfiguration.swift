//
//  SentinelConfiguration.swift
//  Sentinel
//
//  Created by Cliff Gor on 08/12/2026.
//

import Foundation

/// Controls what Sentinel records and whether it is active at all.
public struct SentinelConfiguration: Sendable, Equatable {

    /// When `false`, the interceptor is a pure pass-through: nothing is logged and Chaos Mode never fires.
    /// Defaults to `true` only in `DEBUG` builds, so release builds never capture traffic unless you opt in.
    public var isEnabled: Bool

    /// The maximum number of transactions kept in memory. The oldest are dropped first.
    public var maxTransactions: Int

    /// When `false`, response bodies are not stored (status codes and headers still are).
    public var capturesResponseBodies: Bool

    /// Header fields whose values are replaced with ``redactionMarker`` before they are stored.
    /// Matching is case-insensitive. The request and response your app receives are never modified.
    public var redactedHeaderFields: Set<String>

    /// The value stored in place of a redacted header.
    public static let redactionMarker = "<redacted>"

    /// Credentials and session headers that are redacted by default.
    public static let defaultRedactedHeaderFields: Set<String> = [
        "Authorization",
        "Proxy-Authorization",
        "Cookie",
        "Set-Cookie",
        "X-API-Key",
        "X-Auth-Token",
    ]

    /// `true` when Sentinel itself was compiled with the `DEBUG` condition.
    public static let isDebugBuild: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    public init(
        isEnabled: Bool = SentinelConfiguration.isDebugBuild,
        maxTransactions: Int = 500,
        capturesResponseBodies: Bool = true,
        redactedHeaderFields: Set<String> = SentinelConfiguration.defaultRedactedHeaderFields
    ) {
        self.isEnabled = isEnabled
        self.maxTransactions = max(0, maxTransactions)
        self.capturesResponseBodies = capturesResponseBodies
        self.redactedHeaderFields = redactedHeaderFields
    }

    /// The default configuration: enabled in `DEBUG` builds, 500 transactions, credentials redacted.
    public static var `default`: SentinelConfiguration { SentinelConfiguration() }
}

// MARK: - Redaction

extension SentinelConfiguration {

    func isRedacted(_ headerField: String) -> Bool {
        redactedHeaderFields.contains { $0.caseInsensitiveCompare(headerField) == .orderedSame }
    }

    /// Returns a copy of `request` with sensitive header values replaced.
    func redacting(_ request: URLRequest) -> URLRequest {
        guard let headers = request.allHTTPHeaderFields else { return request }
        var copy = request
        for field in headers.keys where isRedacted(field) {
            copy.setValue(Self.redactionMarker, forHTTPHeaderField: field)
        }
        return copy
    }

    /// Returns `response`, rebuilt with sensitive header values replaced if it contains any.
    func redacting(_ response: URLResponse) -> URLResponse {
        guard
            let http = response as? HTTPURLResponse,
            let url = http.url,
            http.allHeaderFields.keys.contains(where: { ($0 as? String).map(isRedacted) ?? false })
        else { return response }

        var fields: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            guard let key = key as? String else { continue }
            fields[key] = isRedacted(key) ? Self.redactionMarker : "\(value)"
        }
        return HTTPURLResponse(url: url, statusCode: http.statusCode, httpVersion: nil, headerFields: fields) ?? response
    }
}
