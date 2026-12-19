//
//  WorkspacesState+CatalogNote.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// What the window says about this Mac's agent, or `nil`: while it was not
    /// reached, while it has not told its catalog yet, and after it refused a change
    /// until one is done. An older agent is said with Retry, also while it is the
    /// older Zutto's copy before it hands the catalog over to this one's, as at the
    /// first launch after an update: the note goes by itself once the daemon is found
    /// running (`.daemon` in `workspacesReduce`).
    var catalogNote: CatalogNote? {
        guard let known = catalog.machines[.thisMac] else {
            return nil
        }

        switch endingEverything {
        case .endingSessions, .endingTheRest:
            return .endingEverything

        case .failed(let left):
            return .agentNotStopped(left)

        case .findingLeftovers, .asking, nil:
            break
        }

        switch known.phase {
        case .unreachable(let reason), .reconnecting(let reason):
            return .unreachable(reason)

        case .connecting:
            return known.view == nil ? .connecting : nil

        case .ready:
            return known.refusal.map(CatalogNote.refused)
        }
    }

    /// Whether the note about this Mac's agent takes the place of the terminal: the
    /// window shows no workspace, or one of this Mac's catalog none of whose panes on
    /// screen is connected to its session. A pane that is connected goes on, as its
    /// holder runs without the agent, and the note is a bar above the panes.
    var catalogNoteFillsTheWindow: Bool {
        guard catalogNote != nil else {
            return false
        }

        guard let selected = selectedWorkspace else {
            return true
        }

        let connected = shownTabs.contains { selected.tabs[id: $0]?.relay?.phase.isConnected == true }

        return catalogMachine(of: selected) == .thisMac && !connected
    }
}
