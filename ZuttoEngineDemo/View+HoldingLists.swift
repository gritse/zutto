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
    /// The engine is told at every update of the drag: a change of the person's own
    /// lets the lists go, and the next update holds them again. On iOS 27.3 there were
    /// two in every drag, its beginning and its end, and none between. A drop is
    /// reported before the drag's end, so the engine still holds when it takes the
    /// move, and "to the end" is the end the person sees.
    ///
    /// **What this does not cover:** the time between the lift and the finger's first
    /// movement. The system says nothing when a row is lifted: the drag's session
    /// begins with the first movement, however long the row was at rest before. **A tab
    /// that comes above the lifted one in that time sends the drop to a wrong place**:
    /// let go at the end of its workspace, the row landed at or near the top, 10 drags
    /// of 10 (iOS 27.3; seen on iOS 27.2 too). It takes a change in that one moment, and
    /// the person sees where the row went and can move it again. The rest does no harm:
    /// the row followed the finger to where it was let go, 10 of 10 each, when another
    /// Zutto changed another row's name, the lifted row's own or a workspace's, or
    /// opened a tab in the workspace below.
    ///
    /// What was tried to know of the lift, in vain: the session's first phase, which
    /// comes with the movement, and a drag container of the screen's own, which is asked
    /// for what is dragged at the lift, but with which a drop was reported at the place
    /// the row came from. A watch for the finger itself, a recognizer on the window, is
    /// more than so short a time is worth.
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
