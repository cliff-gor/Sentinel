//
//  DemoBackend.swift
//  SentinelDemo
//
//  Created by Cliff Gor on 08/12/2026.
//

import Foundation
import Sentinel

/// A pretend server that lives inside the app, so the demo works offline and needs no API keys.
///
/// In a real app you would not need this: `Sentinel.network` wraps `URLSession.shared`
/// and your requests go to your real backend.
struct DemoBackend: NetworkEngine {

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        // Behave like a real network: responses take a moment to arrive.
        try await Task.sleep(for: .milliseconds(Int.random(in: 150...450)))

        let method = request.httpMethod ?? "GET"
        let path = request.url?.path ?? ""

        switch (method, path) {
        case ("GET", "/v1/orders"):
            return try respond(to: request, status: 200, json: Order.samples)
        case ("POST", "/v1/orders"):
            return try respond(to: request, status: 201, json: Order(id: 1045, item: "Flat white", status: .preparing, total: 3.20))
        case ("GET", "/v1/profile"):
            return try respond(to: request, status: 200, json: ["name": "Amina", "loyaltyPoints": "120"])
        default:
            return try respond(to: request, status: 404, json: ["error": "not_found"])
        }
    }

    private func respond(to request: URLRequest, status: Int, json: some Encodable) throws -> (Data, URLResponse) {
        let body = try JSONEncoder().encode(json)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json", "Set-Cookie": "session=demo-session-cookie"]
        )!
        return (body, response)
    }
}
