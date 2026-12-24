//
//  WorkspacesState+CatalogRenewing.swift
//  Zutto
//

import ZuttoRelay

// "Restart Sessions From Before the Update…", for this Mac alone: after an update the
// holders of the tabs that were open run on with the program of the Zutto Agent before
// it, adopted by the new one, which says so of each in its facts (`outdated`). The Zutto
// menu shows the command while one does (`MachineCatalog.outdatedSessions`). One
// question, asked whatever runs, as for "End All Sessions and Quit…", names how many
// tabs, what runs in them and ends, that what is on their screens is lost, whether
// Claude Code is brought back, as the setting says, and which programs are started
// again, as the config lists them (`CloseTarget.renewal`). A yes asks
// this Mac's agent `restart` with `outdated`, while the sessions from before an update
// are still those of the tabs asked about; the request names none, and which they are
// is the agent's to say, by its own program, so one left unanswered when the agent
// goes is dropped, not asked again of the next (`CatalogReducer`, `.connected`), and
// the command is there to ask afresh. The agent answers at once and starts them
// again one at a time, which its events tell: each session is ended as
// `renewing`, its tab says so in place of its terminal (`EndedTab`), and takes it again
// once it is restarted (`letRestartedSessionsBack`). The window keeps nothing of it but
// the request until its answer. When the last of them is restarted, or went, the
// copies' clean-up runs again (`WorkspacesReducer`, `.catalog`), which takes the copy
// they ran from away now. A no changes nothing.

nonisolated extension WorkspacesState {
    /// Whether this Mac has a session from before an update: the menu shows the
    /// command.
    var hasSessionsFromBeforeAnUpdate: Bool {
        catalog.machines[.thisMac]?.outdatedSessions.isEmpty == false
    }

    /// The tabs of this Mac whose sessions are from before an update.
    var outdatedTabs: [WorkspaceTab.ID] {
        let sessions = Set(catalog.machines[.thisMac]?.outdatedSessions.map(\.id) ?? [])

        return workspaces.filter { $0.machine == nil && catalogMachine(of: $0) == .thisMac }
            .flatMap(\.tabs)
            .filter { $0.relay?.session.map { sessions.contains($0.name) } == true }
            .map(\.id)
    }

    /// Whether the sessions from before an update can be started again now: this
    /// Mac's agent answers, nothing else is asked or under way, and none is being
    /// started again already.
    var canRenewSessions: Bool {
        guard let known = catalog.machines[.thisMac], known.phase == .ready, !known.outdatedSessions.isEmpty else {
            return false
        }

        guard known.renewingSessions.isEmpty, !known.isAskedToRenew else {
            return false
        }

        return endingEverything == nil && closing.confirmation == nil && !closing.isQuitting
    }

    /// Asks the person first, about the tabs of the sessions from before an update.
    mutating func requestRenewal() -> [WorkspacesEffect] {
        guard canRenewSessions else {
            return []
        }

        let tabs = outdatedTabs

        guard !tabs.isEmpty else {
            return []
        }

        let target = CloseTarget.renewal(
            tabs: tabs,
            others: thisMacsTabs.count > tabs.count,
            resumesClaude: config.restoresClaudeSessions,
            programs: config.restoredPrograms
        )
        let effects = askBeforeClosing(target, tabs: tabs, unseen: unseenCatalogTabs(tabs), known: programsInFront(of: tabs), closing: closing)

        return effects.map(WorkspacesEffect.closing)
    }

    /// The person said yes: this Mac's agent is asked to start the sessions from
    /// before an update again, while they are still those of the tabs asked about.
    /// What is from before an update is the agent's to say, by its own program: a
    /// newer agent that took the catalog over meanwhile could say every tab is.
    mutating func renewSessions(_ target: CloseTarget) -> [WorkspacesEffect] {
        guard case .renewal(let tabs, _, _, _) = target, outdatedTabs == tabs else {
            return []
        }

        guard var known = catalog.machines[.thisMac], known.phase == .ready else {
            return []
        }

        let request = known.ask { .restartOutdated(id: $0) }

        catalog.machines[.thisMac] = known

        return [.catalog(.send(.thisMac, request))]
    }
}
