//
//  MobileState+Changes.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol

// What the person changes on a machine, each asked through the one doorway
// (`MobileState+Asking.swift`). Before anything is asked, what the change names is
// looked up in the machine's list as it is now, which the objects show unless the
// lists are held: a thing that is gone, or of another machine than the place it was
// to go to, is a failed change and never a request, as the shared library would
// leave such a request out without a word.
//
// These are functions of the whole state, which `mobileReduce` calls, and no
// reducer of a part: each needs the machines, the connections and the shared
// library's catalogs at once, and its whole work is on that last part, which is not
// the engine's own. What the engine keeps of a change is the books
// (`ChangesState`).

nonisolated extension MobileState {
    private mutating func changeLook(of workspace: Workspace.ID, _ request: @escaping (Int) -> CatalogRequest) -> [MobileEffect] {
        let machine = workspace.machine

        guard let shown = list(of: machine)?.shownWorkspaces[workspace] else {
            return fail(.look, about: nil, on: machine, whyMissing(on: machine))
        }

        return change(.look, about: shown.label, on: machine) { known in
            known.askForChanges([request])
        }
    }

    mutating func take(_ action: ChangeAction) -> [MobileEffect] {
        switch action {
        case .newTab(let tab, let workspace, let directory):
            return newTab(tab, in: workspace, directory: directory)

        case .newWorkspace(let workspace, let tab, let folder, let directory):
            return newWorkspace(workspace, with: tab, in: folder, directory: directory)

        // Asked as it is, so that a machine that has too many says so.
        case .newFolder(let folder, let typed):
            guard let name = CatalogEditing.name(Self.name(typed) ?? "") else {
                return []
            }

            return change(.newFolder, about: name, on: folder.machine) { known in
                [known.ask { .create(id: $0, folder: CatalogFolder(id: folder.inCatalog, name: name)) }]
            }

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

        case .setIcon(let workspace, let icon):
            // One no Zutto has in its list would be shown by none.
            guard icon.map({ WorkspaceIconChoice(symbol: $0) != nil }) ?? true else {
                return []
            }

            return changeLook(of: workspace) { id in
                icon.map { .set(id: id, workspace: workspace.inCatalog, icon: $0) }
                    ?? .set(id: id, workspace: workspace.inCatalog, clear: [CatalogRequest.iconField])
            }

        case .setColor(let workspace, let color):
            return changeLook(of: workspace) { id in
                color.map { .set(id: id, workspace: workspace.inCatalog, color: $0.rawValue) }
                    ?? .set(id: id, workspace: workspace.inCatalog, clear: [CatalogRequest.colorField])
            }

        case .renameFolder(let folder, let typed):
            let machine = folder.machine

            guard let shown = list(of: machine)?.folders[folder] else {
                return fail(.rename, about: nil, on: machine, whyMissing(on: machine))
            }

            // A folder has no automatic name: one of blanks is none, and it keeps its own.
            guard let name = CatalogEditing.name(Self.name(typed) ?? "") else {
                return []
            }

            return change(.rename, about: shown.name, on: machine) { known in
                known.askForChanges([{ .rename(id: $0, folder: folder.inCatalog, to: name) }])
            }

        case .deleteFolder(let folder):
            let machine = folder.machine

            guard let shown = list(of: machine)?.folders[folder] else {
                return fail(.delete, about: nil, on: machine, whyMissing(on: machine))
            }

            return change(.delete, about: shown.name, on: machine) { known in
                known.askForChanges([{ .close(id: $0, folder: folder.inCatalog) }])
            }

        case .moveTabs(let tabs, let other, let workspace):
            return move(tabs, before: other, in: workspace)

        case .moveItems(let items, let other, let place):
            return move(items, before: other, in: place)

        case .close(let question):
            return close(question)

        case .putAwayWhatFailed:
            changes.failed = nil

            return []
        }
    }

    /// A name as it is asked: without the blanks around it, and `nil`, for the
    /// automatic one, when nothing is left of it. The shared library cuts a long
    /// one, and would cut one that begins with many blanks down to those.
    private static func name(_ typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)

        return name.isEmpty ? nil : name
    }

    // MARK: New

    private mutating func newTab(_ tab: WorkspaceTab.ID, in workspace: Workspace.ID, directory: String?) -> [MobileEffect] {
        let machine = workspace.machine

        guard let shown = list(of: machine)?.shownWorkspaces[workspace] else {
            return fail(.newTab, about: nil, on: machine, whyMissing(on: machine, isPlace: true))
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
                return fail(.newWorkspace, about: nil, on: machine, whyMissing(on: machine, isPlace: true))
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

    // One drag is one change: a move that names something of another machine, or
    // something that is gone, fails whole and once, and moves nothing.

    /// Tabs to a place of a workspace, which decides the machine.
    private mutating func move(_ tabs: [WorkspaceTab.ID], before other: WorkspaceTab.ID?, in workspace: Workspace.ID) -> [MobileEffect] {
        let machine = workspace.machine

        guard !tabs.isEmpty else {
            return []
        }

        // The one thing that is moved, as its own machine's list calls it.
        let label = tabs.count == 1 ? list(of: tabs[0].machine)?.tabs[tabs[0]]?.label : nil

        if tabs.contains(where: { $0.machine != machine }) || other.map({ $0.machine != machine }) == true {
            return fail(.move, about: label, on: machine, .otherMachine)
        }

        // Every tab that moves is in the list, or the move is about what is gone;
        // and so are the workspace and the tab to stand before, which is one of its
        // tabs, or the place it was to go to is gone.
        guard let list = list(of: machine), tabs.allSatisfy({ list.tabs[$0] != nil }) else {
            return fail(.move, about: label, on: machine, whyMissing(on: machine))
        }

        guard list.shownWorkspaces[workspace] != nil, other.map({ list.tabs[$0]?.workspace == workspace }) ?? true else {
            return fail(.move, about: label, on: machine, whyMissing(on: machine, isPlace: true))
        }

        return change(.move, about: label, on: machine) { known in
            // The workspaces the tabs come from, in the list's order.
            let from = Set(tabs.compactMap { known.view?.session($0.session)?.workspace })
            let sources = (known.view?.listedWorkspaces ?? []).map(\.id).filter { from.contains($0) && $0 != workspace.inCatalog }
            var requests = known.askForChanges(known.moving(panes: tabs.map(\.session), before: other?.session, into: workspace.inCatalog))

            guard !requests.isEmpty else {
                return []
            }

            // A workspace the move left without a tab goes, as when its last tab is
            // closed: only if the agent finds it empty when it comes to it.
            for source in sources where known.view?.sessions(in: source).isEmpty == true {
                requests.append(known.askToClose(workspace: source, onlyIfEmpty: true))
            }

            return requests
        }
    }

    /// Workspaces and folders to a place of a machine's list.
    private mutating func move(_ items: [ListItem.ID], before other: ListItem.ID?, in place: ListPlace) -> [MobileEffect] {
        let machine = place.machine

        guard !items.isEmpty else {
            return []
        }

        let label = items.count == 1 ? list(of: items[0].machine)?.label(of: items[0]) : nil

        if items.contains(where: { $0.machine != machine }) || other.map({ $0.machine != machine }) == true {
            return fail(.move, about: label, on: machine, .otherMachine)
        }

        // Every item that moves is in the list, or the move is about what is gone;
        // and so are the place and the item to stand before, which stands there, or
        // the place it was to go to is gone.
        guard let list = list(of: machine), items.allSatisfy({ list.label(of: $0) != nil }) else {
            return fail(.move, about: label, on: machine, whyMissing(on: machine))
        }

        guard let siblings = list.items(at: place), other.map({ siblings.contains($0) }) ?? true else {
            return fail(.move, about: label, on: machine, whyMissing(on: machine, isPlace: true))
        }

        guard takesChanges(machine), let known = catalog?.machines[machine.catalog] else {
            return fail(.move, about: label, on: machine, .notConnected)
        }

        // A folder into itself, or into a folder inside it, is asked of no machine.
        if case .folder(let target) = place, items.contains(where: { list.isFolder($0, orHolds: target) }) {
            return fail(.move, about: label, on: machine, .intoItself)
        }

        var folder: String?

        if case .folder(let target) = place {
            folder = target.inCatalog
        }

        let moves = known.moving(items: items.map(\.inCatalog), before: other?.inCatalog, inFolder: folder)

        // Whatever else the catalog's rules refuse, the shared library would leave
        // out without a word: it is said, in the catalog's words.
        if let said = known.wordsRefusing(moves) {
            return fail(.move, about: label, on: machine, .refused(said: RemoteStatus.reason(in: said)))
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
    ///
    /// Closing is the one change that can end somebody's work, so what changed since
    /// the question is not done: a question that names a workspace closes of its
    /// tabs only those that are still in it, and one another Zutto moved away
    /// meanwhile runs on where it is, which is no failure. So a last tab that was
    /// moved away stays, and the workspace it left goes, empty. A question about a
    /// tab alone closes that tab wherever it is.
    ///
    /// Not mended, as it would need the protocol: a `close` that waits for a
    /// reconnection is asked again with what else was asked, and a `close` names a
    /// session and nothing of its state. So a tab that had ended, was closed here,
    /// and was started again by somebody before the request reached the agent is
    /// closed running, as on the Mac. The list shows it closed all the while.
    private mutating func close(_ question: ClosingQuestion) -> [MobileEffect] {
        guard let machine = question.workspace?.id.machine ?? question.tabs.first?.id.machine else {
            return []
        }

        let label = question.workspace?.label ?? (question.tabs.count == 1 ? question.tabs.first?.label : nil)

        // A question is about one machine, as the engine makes it.
        if question.tabs.contains(where: { $0.id.machine != machine }) {
            return fail(.close, about: label, on: machine, .otherMachine)
        }

        return change(.close, about: label, on: machine) { known in
            var requests: [CatalogRequest] = []

            for tab in question.tabs {
                guard let workspace = known.view?.session(tab.id.session)?.workspace else {
                    continue
                }

                if let asked = question.workspace?.id.inCatalog, asked != workspace {
                    continue
                }

                requests += known.askToClose(sessions: [tab.id.session], in: workspace)
            }

            if let workspace = question.workspace?.id.inCatalog, known.view?.workspace(workspace) != nil {
                requests.append(known.askToClose(workspace: workspace, onlyIfEmpty: true))
            }

            return requests
        }
    }
}

nonisolated extension ListShown {
    /// What the list calls a workspace or a folder, or `nil` for one it does not have.
    fileprivate func label(of item: ListItem.ID) -> String? {
        switch item {
        case .workspace(let id): shownWorkspaces[id]?.label
        case .folder(let id): folders[id]?.name
        }
    }

    /// What stands at a place of the list, or `nil` for a folder it does not have.
    fileprivate func items(at place: ListPlace) -> [ListItem.ID]? {
        switch place {
        case .topLevel: items
        case .folder(let folder): folders[folder]?.items
        }
    }

    /// Whether an item is this folder, or a folder that holds it, at any depth.
    fileprivate func isFolder(_ item: ListItem.ID, orHolds folder: WorkspaceFolder.ID) -> Bool {
        guard case .folder(let id) = item else {
            return false
        }

        return id == folder || (folders[id]?.items ?? []).contains { isFolder($0, orHolds: folder) }
    }
}
