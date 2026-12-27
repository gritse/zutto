//
//  View+HoldingLists.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

extension View {
    /// Holds the engine's lists as they are while a row of this view is dragged, and lets
    /// them go once the drag has ended, dropped or not. A system list in which a row moves
    /// under a drag, as when another Zutto moves one, can end the app on iOS 27.3.
    ///
    /// The engine is told at every update of the drag, as its `holdLists` asks for.
    func holdingLists(of store: ZuttoStore) -> some View {
        onDragSessionUpdated { session in
            switch session.phase {
            case .initial, .active, .ending:
                store.holdLists(true)

            case .ended, .dataTransferCompleted:
                store.holdLists(false)

            // The engine lets go by itself when the app is left and at the next change.
            @unknown default:
                break
            }
        }
    }
}
