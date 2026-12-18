//
//  EndedTab.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// The selected tab of a catalog's workspace, when its session ended and the tab is
/// not attached: the window says why in place of its terminal, with a button that
/// starts the session again. The window starts nothing by itself: a session lost
/// while no agent ran is started again by its agent (0.6, step 11b), and one that
/// ended otherwise waits for the person. One its agent ended to start it again under
/// its own program, as one from before an update, is on its way back, unless a
/// hand-over or "End All Sessions and Quit" stopped that: its text says both.
nonisolated struct EndedTab: Equatable, Sendable {
    let tab: WorkspaceTab.ID

    /// Why the session ended, as its agent says, or `nil` when it says nothing.
    let reason: CatalogEndReason?

    /// Whether the last Start Again failed: the agent refused it, or its holder
    /// never listened.
    var startFailed = false

    /// Whether Start Again can be asked: its agent answers.
    var canStartAgain = true

    var text: String {
        let ended = switch reason {
        case .lost?:
            String(localized: "This tab's session was lost: its machine restarted, or its process was ended.")

        case .exited?:
            String(localized: "This tab's shell ended as soon as it started.")

        case .asked?:
            String(localized: "This tab's session was ended.")

        case .renewing?:
            String(localized: "This tab's session was ended to be started again under the newest Zutto Agent. If it stays like this, Start Again starts it.")

        default:
            String(localized: "This tab's session ended.")
        }

        return startFailed ? ended + " " + String(localized: "Starting it again failed.") : ended
    }

    /// Why Start Again cannot be asked now, or `nil` when it can.
    var waitText: String? {
        canStartAgain ? nil : String(localized: "Start Again waits until Zutto Agent there answers.")
    }
}
