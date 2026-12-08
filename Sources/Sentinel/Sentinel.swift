//
//  Sentinel.swift
//  Sentinel
//
//  Created by Cliff Gor on 01/04/2026.
//

import Foundation

/// The main entry point for Sentinel.
///
/// A namespace for the shared instances, so there is only ever one source of truth for your logs.
public enum Sentinel {

    /// The shared inspector that holds all network logs and Chaos configuration.
    public static let inspector = SentinelInspector()

    /// The shared interceptor to inject into your network layer. Wraps `URLSession.shared`.
    public static let network = SentinelInterceptor(innerEngine: URLSession.shared, inspector: inspector)

    /// Replaces the shared configuration, e.g. to enable Sentinel in a release-configured staging build.
    public static func configure(_ configuration: SentinelConfiguration) async {
        await inspector.updateConfiguration(configuration)
    }

    /// Turns Chaos Mode on or off. Active for every request made after this call returns.
    public static func enableChaosMode(_ enabled: Bool) async {
        await inspector.setChaosMode(enabled)
    }

    /// Chooses what Chaos Mode simulates (default: ``ChaosConfiguration/serviceUnavailable``).
    public static func setChaosConfiguration(_ configuration: ChaosConfiguration) async {
        await inspector.setChaosConfiguration(configuration)
    }

    /// Fire-and-forget variant kept for source compatibility.
    @available(*, deprecated, message: "Use `await Sentinel.enableChaosMode(_:)` so Chaos Mode is active before your next request.")
    public static func enableChaosMode(_ enabled: Bool) {
        Task { await inspector.setChaosMode(enabled) }
    }
}
