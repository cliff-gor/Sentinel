//
//  SentinelListView.swift
//  Sentinel
//
//  Created by Cliff Gor on 01/04/2026.
//

import SwiftUI

public struct SentinelListView: View {
    @StateObject private var viewModel: SentinelViewModel

    public init(inspector: SentinelInspector = Sentinel.inspector) {
        _viewModel = StateObject(wrappedValue: SentinelViewModel(inspector: inspector))
    }

    public var body: some View {
        NavigationStack {
            List(viewModel.transactions) { transaction in
                TransactionRow(transaction: transaction)
            }
            .overlay {
                if viewModel.transactions.isEmpty {
                    Text("No requests yet")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Sentinel Logs")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Clear", role: .destructive) {
                        viewModel.clearTransactions()
                    }
                    .disabled(viewModel.transactions.isEmpty)

                    Toggle("Chaos Mode", isOn: Binding(
                        get: { viewModel.isChaosModeEnabled },
                        set: { viewModel.setChaosMode($0) }
                    ))
                    .toggleStyle(.switch)
                    .tint(.red)
                }
            }
        }
    }
}

// MARK: - Subcomponents

/// A reusable row to display a single network transaction
struct TransactionRow: View {
    let transaction: NetworkTransaction

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Badge(text: transaction.request.httpMethod ?? "GET", foreground: .white, background: .blue)

                if transaction.isSimulated {
                    Badge(text: "CHAOS", foreground: .red, background: .red.opacity(0.2))
                }

                Spacer()

                // Status code, error, or loading indicator
                if let statusCode = transaction.statusCode {
                    Text("\(statusCode)")
                        .font(.subheadline.bold())
                        .foregroundStyle(color(for: statusCode))
                } else if transaction.error != nil {
                    Badge(text: "ERROR", foreground: .red, background: .red.opacity(0.2))
                } else {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            // The actual URL
            Text(transaction.request.url?.absoluteString ?? "Unknown URL")
                .font(.subheadline)
                .lineLimit(2)

            if let error = transaction.error {
                Text(error.localizedDescription)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }

            // Timestamp
            Text(transaction.timestamp, style: .time)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    /// Determines the color based on standard HTTP status codes
    private func color(for statusCode: Int) -> Color {
        switch statusCode {
        case 200...299: return .green
        case 300...399: return .orange
        default: return .red
        }
    }
}

/// A small rounded label, e.g. the HTTP method.
private struct Badge: View {
    let text: String
    let foreground: Color
    let background: Color

    var body: some View {
        Text(text)
            .font(.caption.bold())
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(background, in: RoundedRectangle(cornerRadius: 4))
    }
}

// MARK: - Preview
#Preview {
    SentinelListView()
}
