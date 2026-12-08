//
//  OrderStore.swift
//  SentinelDemo
//
//  Created by Cliff Gor on 08/12/2026.
//

import Foundation
import Sentinel

struct Order: Codable, Identifiable, Sendable {
    enum Status: String, Codable, Sendable {
        case preparing, ready, delivered
    }

    let id: Int
    let item: String
    let status: Status
    let total: Double

    static let samples: [Order] = [
        Order(id: 1042, item: "Cappuccino", status: .ready, total: 3.50),
        Order(id: 1043, item: "Blueberry muffin", status: .preparing, total: 2.80),
        Order(id: 1041, item: "Iced latte", status: .delivered, total: 4.10),
    ]
}

/// Loads orders through a `NetworkEngine`, the one type your networking code needs to know about.
@MainActor
final class OrderStore: ObservableObject {
    @Published private(set) var orders: [Order] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var isLoading = false

    private let session: NetworkEngine
    private let baseURL = URL(string: "https://api.example.com/v1")!

    /// In your own app, pass `Sentinel.network`.
    init(session: NetworkEngine) {
        self.session = session
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let (data, response) = try await session.data(for: authorized(URLRequest(url: baseURL.appending(path: "orders"))))
            try check(response)
            orders = try JSONDecoder().decode([Order].self, from: data)
            errorMessage = nil
        } catch {
            orders = []
            errorMessage = describe(error)
        }
    }

    /// Fires the other requests a typical home screen makes, so the log has some variety.
    func loadExtras() async {
        _ = try? await session.data(for: authorized(URLRequest(url: baseURL.appending(path: "profile"))))
        _ = try? await session.data(for: URLRequest(url: baseURL.appending(path: "promotions")))
    }

    func placeOrder() async {
        var request = authorized(URLRequest(url: baseURL.appending(path: "orders")))
        request.httpMethod = "POST"
        request.httpBody = Data(#"{"item":"Flat white"}"#.utf8)
        _ = try? await session.data(for: request)
        await load()
    }

    // MARK: - Helpers

    private func authorized(_ request: URLRequest) -> URLRequest {
        var request = request
        // Sentinel redacts this header in its log; your server still receives it.
        request.setValue("Bearer demo-token-123", forHTTPHeaderField: "Authorization")
        return request
    }

    private func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse, userInfo: ["status": (response as? HTTPURLResponse)?.statusCode ?? 0])
        }
    }

    private func describe(_ error: Error) -> String {
        switch (error as? URLError)?.code {
        case .notConnectedToInternet?: "You appear to be offline."
        case .timedOut?: "The server took too long to respond."
        default: "The server is having trouble right now."
        }
    }
}
