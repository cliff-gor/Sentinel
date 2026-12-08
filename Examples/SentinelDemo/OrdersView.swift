//
//  OrdersView.swift
//  SentinelDemo
//
//  Created by Cliff Gor on 08/12/2026.
//

import SwiftUI
import Sentinel

struct OrdersView: View {
    @ObservedObject var store: OrderStore
    @Binding var isShowingSentinel: Bool

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("My Orders")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        // Step 2 of the README: a button that opens Sentinel's screen.
                        Button("Network log", systemImage: "ladybug") {
                            isShowingSentinel = true
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("New order", systemImage: "plus") {
                            Task { await store.placeOrder() }
                        }
                    }
                }
                .refreshable { await store.load() }
                .task {
                    await store.load()
                    await store.loadExtras()
                }
                .sheet(isPresented: $isShowingSentinel) {
                    SentinelListView()
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let message = store.errorMessage {
            ErrorStateView(message: message) {
                Task { await store.load() }
            }
        } else if store.orders.isEmpty {
            ProgressView("Loading orders…")
        } else {
            List(store.orders) { order in
                OrderRow(order: order)
            }
        }
    }
}

private struct OrderRow: View {
    let order: Order

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(order.item).font(.headline)
                Text("Order #\(String(order.id))").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text(order.total, format: .currency(code: "USD")).font(.subheadline.monospacedDigit())
                Text(order.status.rawValue.capitalized)
                    .font(.caption.bold())
                    .foregroundStyle(color)
            }
        }
        .padding(.vertical, 4)
    }

    private var color: Color {
        switch order.status {
        case .preparing: .orange
        case .ready: .green
        case .delivered: .secondary
        }
    }
}

/// What users see when a request fails. Chaos Mode lets you check this screen without breaking your server.
private struct ErrorStateView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.icloud")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Couldn't load your orders")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .padding()
    }
}
