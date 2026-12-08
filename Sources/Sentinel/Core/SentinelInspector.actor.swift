//
//  SentinelInspector.actor.swift
//  Sentinel
//
//  Created by Cliff Gor on 01/04/2026.
//

import Foundation

/// The central, thread-safe storage for Sentinel.
/// Manages network logs and configuration states without data races.
public actor SentinelInspector {

    // MARK: - State

    /// Logged transactions, newest first. Capped at ``SentinelConfiguration/maxTransactions``.
    public private(set) var transactions: [NetworkTransaction] = []
    public private(set) var configuration: SentinelConfiguration
    public private(set) var chaosConfiguration: ChaosConfiguration = .serviceUnavailable
    private var chaosEnabled = false

    /// One continuation per listener, so every subscriber receives every update.
    private var subscribers: [UUID: AsyncStream<[NetworkTransaction]>.Continuation] = [:]

    public init(configuration: SentinelConfiguration = .default) {
        self.configuration = configuration
    }

    // MARK: - Stream Publishing

    /// A stream of the current transaction list, re-emitted on every change.
    ///
    /// Each access creates an independent stream, so any number of views can listen at once.
    /// Only the latest snapshot is buffered; a slow listener skips intermediate states rather than queueing them.
    /// The stream unregisters itself when its consuming task ends or is cancelled.
    public var transactionStream: AsyncStream<[NetworkTransaction]> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: [NetworkTransaction].self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let id = UUID()
        subscribers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeSubscriber(id) }
        }
        continuation.yield(transactions)
        return stream
    }

    var subscriberCount: Int { subscribers.count }

    private func removeSubscriber(_ id: UUID) {
        subscribers[id] = nil
    }

    // MARK: - Network Logging

    /// Logs a new outgoing request and returns its unique ID for future updates.
    /// Sensitive headers are redacted according to ``configuration``.
    public func logRequest(_ request: URLRequest) -> UUID {
        insert(NetworkTransaction(request: configuration.redacting(request)))
    }

    /// Updates an existing transaction with its response and data.
    public func logResponse(for id: UUID, response: URLResponse, data: Data) {
        update(id) { transaction in
            transaction.response = configuration.redacting(response)
            transaction.data = configuration.capturesResponseBodies ? data : nil
        }
    }

    /// Marks an existing transaction as failed.
    public func logError(_ error: any Error, for id: UUID) {
        update(id) { $0.error = error }
    }

    /// Removes every logged transaction.
    public func clearTransactions() {
        transactions.removeAll()
        notify()
    }

    /// Called by ``SentinelInterceptor`` once per request, in a single actor hop.
    /// Returns `nil` when Sentinel is disabled, in which case nothing is logged.
    func beginTransaction(for request: URLRequest) -> (id: UUID, chaos: ChaosConfiguration?)? {
        guard configuration.isEnabled else { return nil }
        let chaos = chaosEnabled ? chaosConfiguration : nil
        var transaction = NetworkTransaction(request: configuration.redacting(request))
        transaction.isSimulated = chaos != nil
        return (insert(transaction), chaos)
    }

    // MARK: - Configuration

    public func updateConfiguration(_ configuration: SentinelConfiguration) {
        self.configuration = configuration
        if trimToLimit() { notify() }
    }

    // MARK: - Chaos Engineering Configuration

    public func setChaosMode(_ enabled: Bool) {
        chaosEnabled = enabled
    }

    public func getChaosMode() -> Bool {
        chaosEnabled
    }

    /// Chooses what Chaos Mode simulates. Takes effect on the next intercepted request.
    public func setChaosConfiguration(_ configuration: ChaosConfiguration) {
        chaosConfiguration = configuration
    }

    // MARK: - Private Helpers

    private func insert(_ transaction: NetworkTransaction) -> UUID {
        // Newest first, so the latest traffic appears at the top of the UI.
        transactions.insert(transaction, at: 0)
        trimToLimit()
        notify()
        return transaction.id
    }

    private func update(_ id: UUID, _ change: (inout NetworkTransaction) -> Void) {
        guard let index = transactions.firstIndex(where: { $0.id == id }) else { return }
        change(&transactions[index])
        notify()
    }

    @discardableResult
    private func trimToLimit() -> Bool {
        let overflow = transactions.count - configuration.maxTransactions
        guard overflow > 0 else { return false }
        transactions.removeLast(overflow)
        return true
    }

    /// Pushes the latest state to every listener.
    private func notify() {
        for continuation in subscribers.values {
            continuation.yield(transactions)
        }
    }
}
