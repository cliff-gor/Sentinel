//
//  SentinelInterceptor.swift
//  Sentinel
//
//  Created by Cliff Gor on 01/04/2026.
//

import Foundation

/// A middleware component that intercepts network calls to provide observability and chaos testing.
public final class SentinelInterceptor: NetworkEngine {
    private let innerEngine: NetworkEngine
    private let inspector: SentinelInspector

    /// Injects the underlying network engine (defaults to URLSession) and the inspector that records traffic.
    public init(innerEngine: NetworkEngine = URLSession.shared, inspector: SentinelInspector) {
        self.innerEngine = innerEngine
        self.inspector = inspector
    }

    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        // Disabled (the default in release builds): behave exactly like the inner engine.
        guard let transaction = await inspector.beginTransaction(for: request) else {
            return try await innerEngine.data(for: request)
        }

        do {
            let result: (Data, URLResponse)
            if let chaos = transaction.chaos {
                // Chaos Mode: never touch the network, deliver the configured failure instead.
                result = try await Self.simulate(chaos, for: request)
            } else {
                result = try await innerEngine.data(for: request)
            }
            await inspector.logResponse(for: transaction.id, response: result.1, data: result.0)
            return result
        } catch {
            // Record failures too, so the UI shows an error instead of a spinner that never stops.
            await inspector.logError(error, for: transaction.id)
            throw error
        }
    }

    // MARK: - Chaos

    static func simulate(_ chaos: ChaosConfiguration, for request: URLRequest) async throws -> (Data, URLResponse) {
        if chaos.latency > .zero {
            try await Task.sleep(for: chaos.latency)
        }

        switch chaos.outcome {
        case .transportFailure(let code):
            throw URLError(code, userInfo: [
                NSLocalizedDescriptionKey: "Sentinel Chaos Mode simulated a network failure.",
            ])

        case .httpResponse(let statusCode, let body, let headers):
            var fields = headers
            fields[ChaosConfiguration.simulatedHeaderField] = "true"
            guard
                let url = request.url,
                let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: fields)
            else {
                throw URLError(.badURL)
            }
            return (body, response)
        }
    }
}
