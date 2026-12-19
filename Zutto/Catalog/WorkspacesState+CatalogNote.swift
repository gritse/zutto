//
//  WorkspacesState+CatalogNote.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// What the window says about this Mac's agent, or `nil`: while it was not
    /// reached, while it has not told its catalog yet, and after it refused a change
    /// until one is done. An older agent, met while this Mac's daemon is still being
    /// looked at, is the older Zutto's copy before it hands the catalog over to this
    /// one's, as at the first launch after an update: the window says it connects, and
    /// tries again once the daemon is found running (`.daemon` in `workspacesReduce`),
    /// or says why when it is not.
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
        case .unreachable(.olderVersion) where daemon == .unknown, .reconnecting(.olderVersion) where daemon == .unknown:
            return known.view == nil ? .connecting : nil

        case .unreachable(let reason), .reconnecting(let reason):
            return .unreachable(reason)

        case .connecting:
            return known.view == nil ? .connecting : nil

        case .ready:
            return known.refusal.map(CatalogNote.refused)
        }
    }

    /// Whether the note about this Mac's agent takes the place of the terminal: the
    /// window shows no workspace, or one of this Mac's catalog whose selected tab is
    /// not connected to its session. A tab that is connected goes on, as its holder
    /// runs without the agent, and the note is a bar above it.
    var catalogNoteFillsTheWindow: Bool {
        guard catalogNote != nil else {
            return false
        }

        guard let selected = selectedWorkspace else {
            return true
        }

        let tab = selected.tabs.first { $0.id == selected.selectedTab }

        return catalogMachine(of: selected) == .thisMac && tab?.relay?.phase.isConnected != true
    }
}
