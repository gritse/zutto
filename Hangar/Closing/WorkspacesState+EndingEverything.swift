//
//  WorkspacesState+EndingEverything.swift
//  Hangar
//

import HangarRelay

// "End All Sessions and Quit…", while sessions are on: the holders older Hangars left
// are looked for, then one question says what runs in this Mac's tabs, that the
// sessions of the other Macs are left running, and offers to end the holders left
// behind too. A yes asks this Mac's agent to `end` every session, which keeps them
// as ended because they were asked (`asked`), so that the next start of the agent
// brings the tabs back with plain shells; a reply of 76 is asked again of the next
// agent, as every change is. Once it answered, the window lets go of this Mac's
// agent, has every launch agent of this build's copies booted out and the login jobs
// taken away, ends the holders left behind the person agreed to, and quits, which
// lets go of every Mac's catalog and ends the shared connections. A no, a refusal
// or an agent given up leaves everything as it was.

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
        let otherMacs = catalog.machines.keys.compactMap(\.remoteName).sorted()
        let effects = askBeforeClosing(
            .everything(otherMacs: otherMacs, leftovers: leftovers.count),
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
    mutating func quitAfterEndingEverything() -> [WorkspacesEffect] {
        guard endingEverything == .endingTheRest else {
            return []
        }

        endingEverything = nil
        closing.isQuitting = true

        return [.closing(.quit)]
    }
}
