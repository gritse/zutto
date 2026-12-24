//
//  WorkspacesState+CatalogAsking.swift
//  Zutto
//

import ZuttoRelay

// What the person does to a catalog's workspaces and tabs, asked of the agent. Each
// change is shown at once, laid over the catalog until the agent answers
// (`MachineCatalog.view`), under ids the window makes; the agent's event settles it,
// and a refusal has the window subscribe again from 0, whose snapshot settles it too.
// Nothing is asked of an agent that was not reached, or before it answered
// `subscribe`.

nonisolated extension WorkspacesState {
    /// Asks for a workspace in a machine's catalog, with one tab, and selects it.
    ///
    /// - Parameters:
    ///   - directory: Where the tab's shell starts, a path on that machine, or `nil`
    ///     for its home folder.
    ///   - logIn: The machine whose line to log in is entered in the tab
    ///     ("Log In…"), once its holder listens and the tab is attached, or `nil`.
    ///   - claude: The Claude Code session the tab brings over (an import), which
    ///     the agent resumes in it, or `nil`.
    ///   - line: A line entered in the tab once its holder listens and it is
    ///     attached, or `nil`.
    ///   - folder: The folder of the catalog it is made in, its last (New Workspace in
    ///     Folder, and ⌘N in a workspace of a folder), or `nil` for the top level.
    mutating func askForCatalogWorkspace(
        on machine: CatalogMachine,
        directory: String? = nil,
        loggingIn logIn: RemoteMachine? = nil,
        resuming claude: CatalogClaude? = nil,
        entering line: String? = nil,
        inFolder folder: String? = nil
    ) -> [WorkspacesEffect] {
        guard var known = catalog.machines[machine], known.phase == .ready, mayAskForSessions(on: machine) else {
            return []
        }

        guard let workspace = known.makeID(), let session = known.makeID() else {
            return []
        }

        known.lines[session] = line
        catalog.machines[machine] = known

        if let logIn {
            logIns[machine, default: [:]][session] = logIn
        }

        return ask(workspace, with: session, in: directory, resuming: claude, on: machine, inFolder: folder)
    }

    /// Asks for a first workspace, once each time the agent turned `ready`, when the
    /// catalog has none, whatever the window shows of other machines, so that this
    /// Mac is never left without one, under ids made from the catalog's, so that two
    /// windows on one empty catalog ask for the same one. It is selected only when
    /// nothing is.
    mutating func askForFirstCatalogWorkspace(on machine: CatalogMachine) -> [WorkspacesEffect] {
        guard layoutPhase != .idle, let known = catalog.machines[machine], known.firstWorkspaceDue, mayAskForSessions(on: machine) else {
            return []
        }

        catalog.machines[machine]?.firstWorkspaceDue = false

        guard known.view?.workspaces.isEmpty == true, let ids = known.firstIDs else {
            return []
        }

        return ask(ids.workspace, with: ids.session, on: machine, selecting: selection == nil)
    }

    /// Asks for a tab at the end of a catalog's workspace, its shell in a directory, or
    /// in the home folder with `nil`, and selects it. A line is entered in it once its
    /// holder listens and it is attached.
    mutating func askForCatalogTab(in id: Workspace.ID, directory: String?, entering line: String? = nil) -> [WorkspacesEffect] {
        askForCatalogSession(in: id, directory: directory, entering: line)
    }

    /// Asks for a session in a catalog's workspace, at a place among its sessions or at
    /// the end, with what else is asked with it once its id is known (a split that
    /// shows it, as a new pane is), lays it over the catalog, shows it and selects its
    /// tab. A line is entered in it once its holder listens and it is attached.
    ///
    /// - Parameter more: What else is asked, in order after the session's `create`,
    ///   handed the session's id and the machine's catalog, from whose seed it may
    ///   make ids.
    mutating func askForCatalogSession(
        in id: Workspace.ID,
        directory: String?,
        at index: Int? = nil,
        entering line: String? = nil,
        with more: (String, inout MachineCatalog) -> [CatalogRequest] = { _, _ in [] }
    ) -> [WorkspacesEffect] {
        guard let workspace = workspaces[id: id], let ref = workspace.catalog, let machine = catalogMachine(of: workspace) else {
            return []
        }

        guard var known = catalog.machines[machine], known.phase == .ready, mayAskForSessions(on: machine), let session = known.makeID() else {
            return []
        }

        let request = known.ask { .create(id: $0, session: session, in: ref.workspace, directory: Self.fitting(directory), at: index) }
        let requests = [request] + more(session, &known)

        known.lines[session] = line

        catalog.machines[machine] = known

        let effects = mirrorCatalog(of: machine)

        if let index = workspaces.firstIndex(id: id), let added = workspaces[index].tab(ofSession: session) {
            workspaces[index].selectedTab = added
        }

        return requests.map { .catalog(.send(machine, $0)) } + effects
    }

    /// Asks for the sessions of the tabs that went from a catalog's workspace to be
    /// closed: the person closed them, or their shells ended. A workspace that went
    /// with them is asked for whole (`askToCloseCatalogWorkspace`). What is asked is
    /// laid over the catalog and mirrored at once, as every change is, so that a split
    /// a pane went from shows the rest of it without the agent's event.
    ///
    /// - Parameter before: The workspace as it was before its tabs went.
    mutating func askToCloseCatalogTabs(goneFrom before: Workspace) -> [WorkspacesEffect] {
        guard let ref = before.catalog, let machine = catalogMachine(of: before), let after = workspaces[id: before.id] else {
            return []
        }

        guard var known = catalog.machines[machine] else {
            return []
        }

        let gone = before.tabs.filter { after.tabs[id: $0.id] == nil }.compactMap { $0.relay?.session?.name }
        let requests = gone.map { session in
            known.ask { .close(id: $0, workspace: ref.workspace, session: session) }
        }

        catalog.machines[machine] = known

        guard !requests.isEmpty else {
            return []
        }

        return requests.map { .catalog(.send(machine, $0)) } + mirrorCatalog(of: machine)
    }

    /// Asks for a catalog's workspace that the window closed to be closed, with its
    /// sessions, whose holders the agent ends. One the window closed because its last
    /// tab was moved away is closed only if it is still empty when the agent comes to
    /// it, so that a session another Zutto put into it meanwhile is never ended.
    mutating func askToCloseCatalogWorkspace(_ closed: Workspace, onlyIfEmpty: Bool = false) -> [WorkspacesEffect] {
        guard let ref = closed.catalog, let machine = catalogMachine(of: closed), var known = catalog.machines[machine] else {
            return []
        }

        let request = known.ask { .close(id: $0, workspace: ref.workspace, onlyIfEmpty: onlyIfEmpty ? true : nil) }

        catalog.machines[machine] = known

        return [.catalog(.send(machine, request))]
    }

    /// A directory the agent takes, or `nil`, for the home folder, for one longer than
    /// it takes, which would have the whole request refused.
    static func fitting(_ directory: String?) -> String? {
        directory.flatMap { $0.utf8.count <= CatalogLimits.directoryBytes ? $0 : nil }
    }

    /// Asks for a workspace with a tab, its shell in a directory or at home, shows it
    /// and, unless told not to, selects it.
    private mutating func ask(
        _ workspace: String,
        with session: String,
        in directory: String? = nil,
        resuming claude: CatalogClaude? = nil,
        on machine: CatalogMachine,
        selecting: Bool = true,
        inFolder folder: String? = nil
    ) -> [WorkspacesEffect] {
        guard var known = catalog.machines[machine] else {
            return []
        }

        let entry = CatalogWorkspace(id: workspace, number: freeWorkspaceNumber, folder: folder)
        let first = known.ask { .create(id: $0, entry) }
        let second = known.ask { .create(id: $0, session: session, in: workspace, directory: Self.fitting(directory), claude: claude) }

        catalog.machines[machine] = known

        let effects = mirrorCatalog(of: machine)

        if selecting, let added = workspaces.first(where: { $0.catalog?.workspace == workspace && catalogMachine(of: $0) == machine }) {
            selection = added.id
        }

        return [.catalog(.send(machine, first)), .catalog(.send(machine, second))] + effects
    }
}
