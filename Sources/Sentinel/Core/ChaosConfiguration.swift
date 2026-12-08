//
//  ChaosConfiguration.swift
//  Sentinel
//
//  Created by Cliff Gor on 08/12/2026.
//

import Foundation

/// Describes the failure Sentinel simulates while Chaos Mode is enabled.
public struct ChaosConfiguration: Sendable, Equatable {

    /// What an intercepted request returns instead of hitting the network.
    public enum Outcome: Sendable, Equatable {
        /// Return a synthetic HTTP response, exactly as a real server error would arrive (no error is thrown).
        case httpResponse(statusCode: Int, body: Data = Data(), headers: [String: String] = [:])
        /// Throw a `URLError`, as `URLSession` does for transport failures (offline, timeout, DNS…).
        case transportFailure(URLError.Code)
    }

    public var outcome: Outcome

    /// Extra delay applied before the outcome is delivered, to exercise loading states.
    public var latency: Duration

    public init(outcome: Outcome = .httpResponse(statusCode: 503), latency: Duration = .zero) {
        self.outcome = outcome
        self.latency = latency
    }

    /// The header added to every synthetic response so it can be told apart from a real one.
    public static let simulatedHeaderField = "X-Sentinel-Chaos"

    // MARK: Presets

    /// `503 Service Unavailable`. The default.
    public static let serviceUnavailable = ChaosConfiguration(outcome: .httpResponse(statusCode: 503))
    /// `500 Internal Server Error`.
    public static let internalServerError = ChaosConfiguration(outcome: .httpResponse(statusCode: 500))
    /// `504 Gateway Timeout`.
    public static let gatewayTimeout = ChaosConfiguration(outcome: .httpResponse(statusCode: 504))
    /// `402 Payment Required`.
    public static let paymentRequired = ChaosConfiguration(outcome: .httpResponse(statusCode: 402))
    /// `401 Unauthorized`, e.g. to test session expiry.
    public static let unauthorized = ChaosConfiguration(outcome: .httpResponse(statusCode: 401))
    /// Throws `URLError(.notConnectedToInternet)`.
    public static let offline = ChaosConfiguration(outcome: .transportFailure(.notConnectedToInternet))
    /// Waits 10 seconds, then throws `URLError(.timedOut)`.
    public static let timeout = ChaosConfiguration(outcome: .transportFailure(.timedOut), latency: .seconds(10))
}
