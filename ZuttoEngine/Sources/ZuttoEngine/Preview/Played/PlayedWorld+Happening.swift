//
//  PlayedWorld+Happening.swift
//  ZuttoEngine
//

#if DEBUG

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

// What happens on the played machines without the person's doing: a program
// reports, another Zutto opens, closes or shows a tab, a shell ends. Each is told by
// the machine's agent to whoever follows it, as on a real machine.

extension PlayedWorld {
    /// What another Zutto is called to the sessions.
    private static let anotherZutto = "5A770000-0000-4000-8000-000000000002"

    /// The program in a tab reports this signal from now on, or nothing any more.
    func report(_ signal: TabSignal?, in tab: WorkspaceTab.ID) {
        guard let agent = machine(tab.machine)?.agent else {
            return
        }

        let isClaudeCode = agent.statuses[tab.session]?.contains { $0.app == ProgramStatus.claudeCodeName } == true
        let record = signal.flatMap { PlayedCatalog.record(of: $0, since: .zero, isClaudeCode: isClaudeCode, now: Date()) }

        agent.happen(.status([tab.session: record.map { [$0] } ?? []]))
    }

    /// Another Zutto closes a tab.
    func close(_ tab: WorkspaceTab.ID) {
        machine(tab.machine)?.agent.change(.close(id: 0, session: tab.session))
    }

    /// Another Zutto opens a tab at the end of a workspace.
    func openTab(in workspace: Workspace.ID, called label: String) -> WorkspaceTab.ID? {
        guard let machine = machine(workspace.machine) else {
            return nil
        }

        let session = makeID().uuidString
        let home = machine.system == .mac ? "/Users/kim" : "/home/kim"

        guard machine.agent.change(.create(id: 0, session: session, in: workspace.id.inCatalog, directory: home)) else {
            return nil
        }

        machine.agent.happen(.status([:], titles: [session: label]))
        machine.agent.happen(.facts([session: CatalogFacts(directory: home, executable: "/bin/zsh", pid: 1, atPrompt: true)]))

        return WorkspaceTab.ID(machine: machine.id, session: session)
    }

    /// Another Zutto shows a tab from now on: its session tells the client here so,
    /// and refuses an attach that does not take it back.
    func showElsewhere(_ tab: WorkspaceTab.ID) {
        guard let agent = machine(tab.machine)?.agent else {
            return
        }

        tabs.shownElsewhere.insert(tab)
        tabs.client(of: tab)?.lose(.replaced)
        agent.happen(.status([:], windows: [tab.session: Self.anotherZutto]))
    }

    /// A tab's shell ends, and its session with it: the tab stays, ended.
    func end(_ tab: WorkspaceTab.ID) {
        tabs.client(of: tab)?.endShell()
        machine(tab.machine)?.agent.end(session: tab.session, because: .exited)
    }
}

#endif
