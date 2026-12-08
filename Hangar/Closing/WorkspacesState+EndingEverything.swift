//
//  WorkspacesState+EndingEverything.swift
//  Hangar
//

import HangarRelay

// "End All Sessions and Quit…", while sessions are on (decision 11): the holders older
// Hangars left are looked for, then one question says what runs in this Mac's tabs,
// that this Mac's workspaces and tabs are removed, that the sessions of the machines
// in the list are left running, and offers to end the holders left behind too. A yes
// asks this Mac's agent to `end` every session, which closes every workspace and
// session of its catalog, so that nothing is kept or started again; a reply of 76 is
// asked again of the next agent, as every change is. Nothing new is asked of this
// Mac's catalog from then on. Once it answered, the window lets go of this Mac's
// agent, has the login jobs taken away and every launch agent of this build's agents
// booted out, ends the holders left behind the person agreed to, and quits, which
// lets go of every Mac's catalog and ends the shared connections; a launch agent
// still loaded is said in the note, and the app stays. The note says that it is
// under way meanwhile. A quit asked meanwhile waits for it, but the Mac's own. A no,
// a refusal or an agent given up leaves everything else as it was.

nonisolated extension WorkspacesState {
    /// Whether everything can be ended now: this Mac's sessions are its agent's,
    /// which answers, and nothing else is asked or under way.
    var canEndEverything: Bool {
        catalog.machines[.thisMac]?.phase == .ready && endingEverything == nil && closing.confirmation == nil && !closing.isQuitting
    }

    /// The tabs of this Mac: its catalog's, and its shells of their own.
    var thisMacsTabs: [WorkspaceTab.ID] {
        workspaces.filter { $0.machine == nil }.flatMap(\.tabs).map(\.id)
    }

    /// Begins by looking for the holders left behind.
    mutating func requestEndingEverything() -> [WorkspacesEffect] {
        guard canEndEverything else {
            return []
        }

        let sockets = catalog.machines[.thisMac]?.mirror?.sessions.map(\.socket) ?? []

        endingEverything = .findingLeftovers

        return [.daemon(.findLeftovers(besides: Set(sockets)))]
    }

    /// Asks the question, once the holders left behind are known.
    mutating func ask(endingEverythingWith leftovers: [HolderProcess]) -> [WorkspacesEffect] {
        guard endingEverything == .findingLeftovers else {
            return []
        }

        let tabs = thisMacsTabs
        let otherMachines = remotes.machines.filter(\.isEnabled).map(\.name)
        let effects = askBeforeClosing(
            .everything(otherMachines: otherMachines, leftovers: leftovers.count),
            tabs: tabs,
            unseen: unseenCatalogTabs(tabs),
            known: programsInFront(of: tabs),
            closing: closing
        )

        endingEverything = effects.isEmpty ? nil : .asking(leftovers: leftovers)

        return effects.map(WorkspacesEffect.closing)
    }

    /// The person said yes: this Mac's agent is asked to end every session.
    mutating func endEverything(alsoLeftovers: Bool) -> [WorkspacesEffect] {
        guard case .asking(let leftovers) = endingEverything, var known = catalog.machines[.thisMac] else {
            endingEverything = nil

            return []
        }

        let request = known.ask { .end(id: $0, all: true) }

        catalog.machines[.thisMac] = known

        guard let id = request.id else {
            endingEverything = nil

            return []
        }

        endingEverything = .endingSessions(request: id, leftovers: alsoLeftovers ? leftovers : [])

        return [.catalog(.send(.thisMac, request))]
    }

    /// Follows the agent's answer, after the catalog took a catalog's action: once
    /// it ended every session, what is left is ended; a refusal, or the request given
    /// up with the agent, ends the ending, and the note says why.
    mutating func followEndingEverything(after action: CatalogAction) -> [WorkspacesEffect] {
        guard case .endingSessions(let id, let leftovers) = endingEverything else {
            return []
        }

        if case .replied(.thisMac, let reply) = action, reply.id == id {
            guard reply.status == SessionExitStatus.done else {
                endingEverything = nil

                return []
            }

            endingEverything = .endingTheRest

            return [.catalog(.disconnect(.thisMac)), .daemon(.endEverything(leftovers: leftovers))]
        }

        if catalog.machines[.thisMac]?.pending[id] == nil {
            endingEverything = nil
        }

        return []
    }

    /// Nothing of the agent's runs any more: the app quits, without a question.
    /// Something that is still loaded, or a system that did not say, is told in
    /// the note, and the app stays.
    mutating func quitAfterEndingEverything(left: [String]?) -> [WorkspacesEffect] {
        guard endingEverything == .endingTheRest else {
            return []
        }

        guard left?.isEmpty == true else {
            endingEverything = .failed(left: left)

            return []
        }

        endingEverything = nil
        closing.isQuitting = true

        return [.closing(.quit)]
    }

    /// Whether this Mac's catalog may be asked for a new workspace, a new tab or a
    /// session started again: not once every session is being ended.
    func mayAskForSessions(on machine: CatalogMachine) -> Bool {
        machine != .thisMac || endingEverything?.isPastAsking != true
    }
}
