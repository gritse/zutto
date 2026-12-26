//
//  MobileState+Changes.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

// What the person changes on a machine, each asked through the one doorway
// (`MobileState+Asking.swift`). Before anything is asked, what the change names is
// looked up in the machine's list as the objects show it: a thing that is gone, or
// of another machine than the place it was to go to, is a failed change and never a
// request, as the shared library would leave such a request out without a word.

nonisolated extension MobileState {
    mutating func take(_ action: ChangeAction) -> [MobileEffect] {
        switch action {
        case .newTab(let tab, let workspace, let directory):
            return newTab(tab, in: workspace, directory: directory)

        case .newWorkspace(let workspace, let tab, let folder, let directory):
            return newWorkspace(workspace, with: tab, in: folder, directory: directory)

        case .renameTab(let tab, let typed):
            let machine = tab.machine

            guard let shown = list(of: machine)?.tabs[tab] else {
                return fail(.rename, about: nil, on: machine, whyMissing(on: machine))
            }

            return change(.rename, about: shown.label, on: machine) { known in
                known.askForChanges(MachineCatalog.renaming(session: tab.session, in: shown.workspace.inCatalog, to: Self.name(typed)))
            }

        case .renameWorkspace(let workspace, let typed):
            let machine = workspace.machine

            guard let shown = list(of: machine)?.shownWorkspaces[workspace] else {
                return fail(.rename, about: nil, on: machine, whyMissing(on: machine))
            }

            return change(.rename, about: shown.label, on: machine) { known in
                known.askForChanges(MachineCatalog.renaming(workspace: workspace.inCatalog, to: Self.name(typed)))
            }

        case .moveTabs(let tabs, let other, let workspace):
            return move(tabs, before: other, in: workspace)

        case .moveItems(let items, let other, let folder):
            return move(items, before: other, in: folder)

        case .close(let question):
            return close(question)

        case .putAwayWhatFailed:
            changes.failed = nil

            return []
        }
    }

    /// A name as it is asked: `nil`, for the automatic one, for one that is empty or
    /// of blanks alone. The shared library cuts a long one.
    private static func name(_ typed: String) -> String? {
        typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : typed
    }

    // MARK: New

    private mutating func newTab(_ tab: WorkspaceTab.ID, in workspace: Workspace.ID, directory: String?) -> [MobileEffect] {
        let machine = workspace.machine

        guard let shown = list(of: machine)?.shownWorkspaces[workspace] else {
            return fail(.newTab, about: nil, on: machine, whyMissing(on: machine))
        }

        return change(.newTab, about: shown.label, on: machine) { known in
            [known.askForTab(tab.session, in: workspace.inCatalog, directory: directory)]
        }
    }

    private mutating func newWorkspace(_ workspace: Workspace.ID, with tab: WorkspaceTab.ID, in folder: WorkspaceFolder.ID?, directory: String?) -> [MobileEffect] {
        let machine = workspace.machine
        var label: String?

        if let folder {
            guard folder.machine == machine else {
                return fail(.newWorkspace, about: nil, on: machine, .otherMachine)
            }

            guard let shown = list(of: machine)?.folders[folder] else {
                return fail(.newWorkspace, about: nil, on: machine, whyMissing(on: machine))
            }

            label = shown.name
        }

        return change(.newWorkspace, about: label, on: machine, making: workspace.inCatalog) { known in
            known.askForWorkspace(
                workspace.inCatalog,
                number: known.freeWorkspaceNumber,
                inFolder: folder?.inCatalog,
                withTab: tab.session,
                directory: directory
            )
        }
    }

    // MARK: Moving

    /// Tabs to a place of a workspace. The place decides the machine: a tab of
    /// another machine stays where it is, a tab that is gone is nothing to move,
    /// and each is said once. The rest is moved.
    private mutating func move(_ tabs: [WorkspaceTab.ID], before other: WorkspaceTab.ID?, in workspace: Workspace.ID) -> [MobileEffect] {
        let machine = workspace.machine

        guard !tabs.isEmpty else {
            return []
        }

        guard let list = list(of: machine), list.shownWorkspaces[workspace] != nil else {
            return fail(.move, about: nil, on: machine, whyMissing(on: machine))
        }

        let here = tabs.filter { $0.machine == machine }
        let listed = here.filter { list.tabs[$0] != nil }
        let label = listed.count == 1 && tabs.count == 1 ? list.tabs[listed[0]]?.label : nil

        if let other, other.machine != machine {
            return fail(.move, about: label, on: machine, .otherMachine)
        }

        // The place is a tab of this workspace, or it is gone.
        if let other, list.tabs[other]?.workspace != workspace {
            return fail(.move, about: label, on: machine, whyMissing(on: machine))
        }

        if let elsewhere = tabs.first(where: { $0.machine != machine }) {
            let known = tabs.count == 1 ? self.list(of: elsewhere.machine)?.tabs[elsewhere]?.label : nil

            _ = fail(.move, about: known, on: machine, .otherMachine)
        }

        if listed.count < here.count {
            _ = fail(.move, about: nil, on: machine, whyMissing(on: machine))
        }

        guard !listed.isEmpty else {
            return []
        }

        return change(.move, about: label, on: machine) { known in
            known.askForChanges(known.moving(tabs: listed.map(\.session), before: other?.session, into: workspace.inCatalog))
        }
    }

    /// Workspaces and folders to a place of a machine's list. The machine is the
    /// folder's, else the other item's, else the first moved item's.
    private mutating func move(_ items: [ListItem.ID], before other: ListItem.ID?, in folder: WorkspaceFolder.ID?) -> [MobileEffect] {
        guard !items.isEmpty, let machine = folder?.machine ?? other?.machine ?? items.first?.machine else {
            return []
        }

        guard let list = list(of: machine) else {
            return fail(.move, about: nil, on: machine, whyMissing(on: machine))
        }

        let here = items.filter { $0.machine == machine }
        let listed = here.filter { list.has($0) }
        let label = listed.count == 1 && items.count == 1 ? list.label(of: listed[0]) : nil

        if let other, other.machine != machine {
            return fail(.move, about: label, on: machine, .otherMachine)
        }

        // The place is a folder the list has, or its top level, and the other item
        // stands there; else it is gone.
        let siblings: [ListItem.ID]? = folder == nil ? list.items : folder.flatMap { list.folders[$0]?.items }

        guard let siblings, other.map({ siblings.contains($0) }) ?? true else {
            return fail(.move, about: label, on: machine, whyMissing(on: machine))
        }

        if let elsewhere = items.first(where: { $0.machine != machine }) {
            let known = items.count == 1 ? self.list(of: elsewhere.machine)?.label(of: elsewhere) : nil

            _ = fail(.move, about: known, on: machine, .otherMachine)
        }

        if listed.count < here.count {
            _ = fail(.move, about: nil, on: machine, whyMissing(on: machine))
        }

        guard !listed.isEmpty, let known = catalog?.machines[machine.catalog] else {
            return []
        }

        let moves = known.moving(items: listed.map(\.inCatalog), before: other?.inCatalog, inFolder: folder?.inCatalog)

        // What the catalog's rules refuse, as a folder moved into itself, the shared
        // library would leave out without a word: it is said, in the catalog's words.
        if let said = known.wordsRefusing(moves) {
            return fail(.move, about: label, on: machine, takesChanges(machine) ? .refused(said: said) : .notConnected)
        }

        return change(.move, about: label, on: machine) { known in
            known.askForChanges(moves)
        }
    }

    // MARK: Closing

    /// What closing a tab would end, with its workspace when it is the last tab
    /// there. `nil` when the tab is not in its machine's list.
    func closingQuestion(for tab: WorkspaceTab.ID) -> ClosingQuestion? {
        guard let list = list(of: tab.machine), let shown = list.tabs[tab] else {
            return nil
        }

        let workspace = list.shownWorkspaces[shown.workspace]
        let isLast = workspace?.tabs == [tab]

        return ClosingQuestion(
            tabs: [ClosingQuestion.Entry(id: tab, label: shown.label, running: shown.running)],
            workspace: isLast ? workspace.map { ClosingQuestion.WorkspaceEntry(id: shown.workspace, label: $0.label) } : nil
        )
    }

    /// What closing a workspace would end: each of its tabs, and the workspace.
    /// `nil` when the workspace is not in its machine's list.
    func closingQuestion(for workspace: Workspace.ID) -> ClosingQuestion? {
        guard let list = list(of: workspace.machine), let shown = list.shownWorkspaces[workspace] else {
            return nil
        }

        let tabs = shown.tabs.compactMap { tab in
            list.tabs[tab].map { ClosingQuestion.Entry(id: tab, label: $0.label, running: $0.running) }
        }

        return ClosingQuestion(tabs: tabs, workspace: ClosingQuestion.WorkspaceEntry(id: workspace, label: shown.label))
    }

    /// Closes what the person was asked about: each tab by itself, and then the
    /// workspace only if the agent finds it empty when it comes to it, so that a tab
    /// another Zutto opened there meanwhile survives, and the workspace with it. A
    /// tab that is gone by now is closed already, and nothing is asked for it.
    private mutating func close(_ question: ClosingQuestion) -> [MobileEffect] {
        guard let machine = question.workspace?.id.machine ?? question.tabs.first?.id.machine else {
            return []
        }

        let here = question.tabs.filter { $0.id.machine == machine }
        let label = question.workspace?.label ?? (question.tabs.count == 1 ? question.tabs.first?.label : nil)

        if let elsewhere = question.tabs.first(where: { $0.id.machine != machine }) {
            _ = fail(.close, about: question.tabs.count == 1 ? elsewhere.label : nil, on: machine, .otherMachine)
        }

        return change(.close, about: label, on: machine) { known in
            var requests: [CatalogRequest] = []

            for tab in here {
                if let workspace = known.view?.session(tab.id.session)?.workspace {
                    requests += known.askToClose(sessions: [tab.id.session], in: workspace)
                }
            }

            if let workspace = question.workspace?.id.inCatalog, known.view?.workspace(workspace) != nil {
                requests.append(known.askToClose(workspace: workspace, onlyIfEmpty: true))
            }

            return requests
        }
    }
}

nonisolated extension ListShown {
    /// Whether the list has a workspace or a folder.
    fileprivate func has(_ item: ListItem.ID) -> Bool {
        label(of: item) != nil
    }

    /// What the list calls a workspace or a folder, or `nil` for one it does not have.
    fileprivate func label(of item: ListItem.ID) -> String? {
        switch item {
        case .workspace(let id): shownWorkspaces[id]?.label
        case .folder(let id): folders[id]?.name
        }
    }
}

nonisolated extension MachineCatalog {
    /// What the catalog, as it is shown, would refuse of these changes, made one
    /// after the other, in its own words: what the machine's agent would say, as
    /// both go by the same rules. `nil` when it takes them all.
    fileprivate func wordsRefusing(_ changes: [(Int) -> CatalogRequest]) -> String? {
        guard var shown = view else {
            return nil
        }

        for change in changes {
            let reply = shown.apply(change(0), socketFolder: "").reply

            if reply.status != SessionExitStatus.done {
                return RemoteStatus.reason(in: reply.message ?? "status \(reply.status ?? 0)")
            }
        }

        return nil
    }
}
