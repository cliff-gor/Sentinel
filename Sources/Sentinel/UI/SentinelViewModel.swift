//
//  SentinelViewModel.swift
//  Sentinel
//
//  Created by Cliff Gor on 01/04/2026.
//

import Foundation
import SwiftUI

@MainActor
public final class SentinelViewModel: ObservableObject {
    @Published public private(set) var transactions: [NetworkTransaction] = []
    @Published public private(set) var isChaosModeEnabled: Bool = false

    private let inspector: SentinelInspector
    private var streamTask: Task<Void, Never>?
    /// The most recent chaos write. Each write waits for the previous one, so rapid toggles apply in order.
    private var chaosTask: Task<Void, Never>?

    // We inject the global inspector by default
    public init(inspector: SentinelInspector = Sentinel.inspector) {
        self.inspector = inspector

        // Holds `self` weakly: the task must not keep the view model alive.
        // It is cancelled in `deinit`, which also ends the stream and unregisters the listener.
        streamTask = Task { [weak self, inspector] in
            let chaosEnabled = await inspector.getChaosMode()
            self?.applyInitialChaosState(chaosEnabled)

            for await updatedList in await inspector.transactionStream {
                guard let self else { return }
                self.transactions = updatedList
            }
        }
    }

    deinit {
        streamTask?.cancel()
    }

    /// Sets Chaos Mode. The UI updates immediately; the inspector is updated in call order.
    public func setChaosMode(_ enabled: Bool) {
        isChaosModeEnabled = enabled
        let previous = chaosTask
        chaosTask = Task { [inspector] in
            await previous?.value
            await inspector.setChaosMode(enabled)
        }
    }

    public func toggleChaosMode() {
        setChaosMode(!isChaosModeEnabled)
    }

    public func clearTransactions() {
        Task { [inspector] in await inspector.clearTransactions() }
    }

    private func applyInitialChaosState(_ enabled: Bool) {
        // Don't overwrite a change the user already made while the initial value was loading.
        guard chaosTask == nil else { return }
        isChaosModeEnabled = enabled
    }
}
