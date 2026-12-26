//
//  View+HoldingLists.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

extension View {
    /// Holds the engine's lists as they are while a row of this view is dragged,
    /// and lets them go when the drag has ended, dropped or not. A system list in
    /// which a row moved while another of its rows was dragged, as when another
    /// Zutto moves one meanwhile, ended the app when that was tried on iOS 27.3; on
    /// iOS 27.2 it loses the drag, and the row is not moved.
    ///
    /// The engine is told at every update of the drag, not only at its first: a
    /// change of the person's own lets the lists go, and the next update holds them
    /// again.
    ///
    /// Started with `-withoutHold`, the app holds nothing, for whoever wants to see
    /// what the hold is for.
    func holdingLists(of store: ZuttoStore) -> some View {
        onDragSessionUpdated { session in
            guard !ProcessInfo.processInfo.arguments.contains("-withoutHold") else {
                return
            }

            switch session.phase {
            // It begins or goes on, also while what was dropped is taken.
            case .initial, .active, .ending:
                store.holdLists(true)

            // It is over: dropped, cancelled, or what was dragged is handed over.
            case .ended, .dataTransferCompleted:
                store.holdLists(false)

            // A phase this app does not know yet changes nothing: the engine lets
            // go by itself when the person changes something, when the app is left
            // and when it becomes active again.
            @unknown default:
                break
            }
        }
    }
}
