//
//  SentinelDemoApp.swift
//  SentinelDemo
//
//  Created by Cliff Gor on 08/12/2026.
//

import SwiftUI
import Sentinel

@main
struct SentinelDemoApp: App {
    // Step 1 of the README: give your networking code a Sentinel-wrapped engine.
    // In your own app this is simply `OrderStore(session: Sentinel.network)`.
    // The demo wraps a pretend in-app server instead of URLSession, so it runs offline.
    @StateObject private var store = OrderStore(
        session: SentinelInterceptor(innerEngine: DemoBackend(), inspector: Sentinel.inspector)
    )
    @State private var isShowingSentinel = false

    var body: some Scene {
        WindowGroup {
            OrdersView(store: store, isShowingSentinel: $isShowingSentinel)
        }
    }
}
