//
//  EndedTab.swift
//  Hangar
//

import Foundation
import HangarRelay

/// The selected tab of a catalog's workspace, when its session ended and the tab is
/// not attached: the window says why in place of its terminal, with a button that
/// starts the session again. The window starts nothing by itself: a session lost
/// while no agent ran is started again by its agent (0.6, step 11b), and one that
/// ended otherwise waits for the person.
nonisolated struct EndedTab: Equatable, Sendable {
    let tab: WorkspaceTab.ID

    /// Why the session ended, as its agent says, or `nil` when it says nothing.
    let reason: CatalogEndReason?

    var text: String {
        switch reason {
        case .lost?:
            String(localized: "This tab's session was lost: its Mac restarted, or its process was ended.")

        case .exited?:
            String(localized: "This tab's shell ended as soon as it started.")

        case .asked?:
            String(localized: "This tab's session was ended.")

        default:
            String(localized: "This tab's session ended.")
        }
    }
}
