//
//  WorkspacesState+CatalogEnded.swift
//  Zutto
//

import ZuttoRelay

// A catalog's tabs whose sessions ended. The window starts none of them by itself: the
// agent starts again at its start the sessions lost while it did not run, and the
// person the others, with Start Again (`EndedTab`). A tab that lost its session takes
// it again once anyone started it again.

nonisolated extension WorkspacesState {
    /// Has the agent start the session of a catalog's tab again, when the person
    /// asks and the catalog says it ended; the tab attaches once the agent answers
    /// that its holder listens. A session's new shell brings back what ran in it as
    /// the settings of the Zutto on its Mac say, which the agent has.
    mutating func restartCatalogTab(_ id: WorkspaceTab.ID) -> [WorkspacesEffect] {
        guard let index = workspaces.firstIndex(id: id.workspace), let relay = workspaces[index].tabs[id: id]?.relay, let session = relay.session else {
            return []
        }

        guard relay.phase == .unattached || relay.phase.loss != nil, let machine = catalogMachine(of: workspaces[index]), mayAskForSessions(on: machine) else {
            return []
        }

        // A holder is started only by an agent that answers.
        guard var known = catalog.machines[machine], known.phase == .ready, let view = known.view, !known.isStarting(session.name), view.session(session.name)?.state == .ended else {
            return []
        }

        let request = known.ask { .restart(id: $0, session: session.name) }

        catalog.machines[machine] = known
        workspaces[index].tabs[id: id]?.relay?.phase = .rejoining
        workspaces[index].tabs[id: id]?.relay?.attachTries = 0

        let letGo: [WorkspacesEffect] = relay.phase.loss != nil ? [.tabs(.letGoOfSession(id))] : []

        return letGo + [.catalog(.send(machine, request))]
    }

    /// The selected tab of the selected workspace, when it is a catalog's whose
    /// session ended and it is not attached: the window says why, and offers to
    /// start it again once its agent answers.
    var selectedEndedTab: EndedTab? {
        selectedWorkspace?.selectedTab.flatMap(endedTab(for:))
    }

    /// A pane, when it is a catalog's whose session ended, as for the selected tab
    /// (`selectedEndedTab`).
    func endedTab(for id: WorkspaceTab.ID) -> EndedTab? {
        guard let workspace = workspaces[id: id.workspace], let machine = catalogMachine(of: workspace) else {
            return nil
        }

        guard let relay = workspace.tabs[id: id]?.relay, let session = relay.session, relay.phase == .unattached || relay.phase.loss != nil else {
            return nil
        }

        guard let known = catalog.machines[machine], let ended = known.view?.session(session.name), ended.state == .ended else {
            return nil
        }

        // A start the agent refused, or whose holder never listened, leaves this.
        return EndedTab(tab: id, reason: ended.endReason, startFailed: relay.phase == .lost(.unreachable), canStartAgain: known.phase == .ready)
    }

    /// Lets the tabs that lost their sessions take them again once another window,
    /// or the agent, started them again: each is put back to wait, and is attached
    /// when shown. A tab another Zutto took stays as it is.
    ///
    /// - Parameter before: The machine's catalog as the window had it before.
    mutating func letRestartedSessionsBack(on machine: CatalogMachine?, before: Catalog?) -> [WorkspacesEffect] {
        guard let machine, let before, let after = catalog.machines[machine]?.view else {
            return []
        }

        let restarted = Set(after.sessions.filter { $0.state == .running && before.session($0.id)?.state == .ended }.map(\.id))

        guard !restarted.isEmpty else {
            return []
        }

        var effects: [WorkspacesEffect] = []

        for workspace in workspaces.indices where catalogMachine(of: workspaces[workspace]) == machine {
            for tab in workspaces[workspace].tabs.indices {
                guard let relay = workspaces[workspace].tabs[tab].relay, let name = relay.session?.name, restarted.contains(name) else {
                    continue
                }

                guard let loss = relay.phase.loss, loss != .replaced else {
                    continue
                }

                workspaces[workspace].tabs[tab].relay?.phase = .unattached
                workspaces[workspace].tabs[tab].relay?.attachTries = 0
                effects.append(.tabs(.letGoOfSession(workspaces[workspace].tabs[tab].id)))
            }
        }

        return effects
    }
}
