//
//  WorkspacesState+AgentReports.swift
//  Hangar
//

import Foundation
import HangarRelay

// What a catalog's agent tells of its sessions beside the catalog, as the tabs take it
// (`MachineCatalog.statuses`, `titles`, `facts`): the dot and the sound of a catalog's
// tab come from the agent's `status` events alone, whether the tab is attached or
// not, and what its stream reports is not taken (`tabsReduce`). A tab that is not
// attached has the agent's title; every tab has the directory its shell is in, which
// a new tab starts in, and the program in front of it, which the question before
// closing names.
//
// What a snapshot tells, and the `status` event that follows a subscription, is what
// the programs did while the window did not hear: the tabs take it without a sound
// (`workspacesReduce`), and an outcome the person had seen before the app was quit is
// still seen.

nonisolated extension WorkspacesState {
    /// Whether what an action tells of a catalog's sessions is told without a sound:
    /// a snapshot, and whatever comes before the subscription is answered.
    func reportsAreQuiet(_ action: WorkspacesAction) -> Bool {
        guard case .catalog(.told(let machine, let event)) = action else {
            return false
        }

        return event.event == CatalogEvent.snapshotWord || catalog.machines[machine]?.subscription != nil
    }

    /// The tabs of a machine's catalog, by their session's id.
    func catalogTabs(on machine: CatalogMachine) -> [String: WorkspaceTab.ID] {
        var tabs: [String: WorkspaceTab.ID] = [:]

        for workspace in workspaces where catalogMachine(of: workspace) == machine {
            for tab in workspace.tabs {
                if let session = tab.relay?.session {
                    tabs[session.name] = tab.id
                }
            }
        }

        return tabs
    }

    /// Has the tabs of a machine's catalog take what its agent last told of their
    /// sessions. A status whose activity changed marks the tab as one the person has
    /// not seen, unless it is told quietly and is what they saw before.
    mutating func takeAgentReports(of machine: CatalogMachine, quietly: Bool) {
        guard let known = catalog.machines[machine] else {
            return
        }

        for (session, id) in catalogTabs(on: machine) {
            guard let workspace = workspaces.firstIndex(id: id.workspace), let index = workspaces[workspace].tabs.firstIndex(id: id) else {
                continue
            }

            var tab = workspaces[workspace].tabs[index]
            let status = known.statuses[session].flatMap(ProgramStatus.init)

            if status != tab.status {
                if status?.activity != tab.status?.activity {
                    tab.outcomeWasSeen = false
                }

                tab.status = status
            }

            if quietly, let seen = tab.relay?.outcomeSeenBefore {
                tab.relay?.outcomeSeenBefore = nil
                tab.outcomeWasSeen = tab.outcomeWasSeen || status?.activity == seen
            }

            if tab.relay?.phase.isConnected != true {
                let title = known.titles[session]?.trimmingCharacters(in: .whitespacesAndNewlines)

                tab.title = title?.isEmpty == false ? known.titles[session] : nil
            }

            if let directory = known.facts[session]?.directory {
                tab.directory = directory
            }

            workspaces[workspace].tabs[index] = tab
        }
    }

    /// What the agents say runs in front of each of these tabs that is a catalog's:
    /// the program's name, "a program" when it is not known which, or `nil` for a
    /// shell at its prompt. A tab its agent did not look at, or could not tell, is
    /// not in it.
    func programsInFront(of ids: [WorkspaceTab.ID]) -> [WorkspaceTab.ID: String?] {
        var programs: [WorkspaceTab.ID: String?] = [:]

        for id in ids {
            guard let workspace = workspaces[id: id.workspace], let machine = catalogMachine(of: workspace) else {
                continue
            }

            guard let session = workspace.tabs[id: id]?.relay?.session?.name, let facts = catalog.machines[machine]?.facts[session] else {
                continue
            }

            switch facts.atPrompt {
            case true?:
                programs[id] = .some(nil)

            case false?:
                let name = facts.executable.map { ($0 as NSString).lastPathComponent }

                programs[id] = .some(name ?? String(localized: "a program"))

            case nil:
                continue
            }
        }

        return programs
    }
}
