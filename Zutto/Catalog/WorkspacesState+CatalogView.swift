//
//  WorkspacesState+CatalogView.swift
//  Zutto
//

// How the window shows a machine's catalog, kept between launches by the catalog's
// ids (`SavedCatalogView`): the selected workspace, the selected tab of each, the pane
// each split tab had focused, what the person had seen of the program in each tab,
// and the folders they collapsed. The layout brings it back before the catalog is
// known; the first mirror of the machine takes it.

nonisolated extension WorkspacesState {
    /// How the window shows each catalog, as the layout keeps it: as it is now for a
    /// catalog it shows, and as the layout brought it for one it has not shown yet.
    var catalogViews: [SavedCatalogView] {
        let shown = catalog.machines.keys.filter { catalog.machines[$0]?.view != nil }
        let views = shown.map(savedView(of:)) + savedCatalogViews.filter { saved in
            !shown.contains { $0.savedName == saved.machine }
        }

        return views.filter { !$0.isEmpty }.sorted { ($0.machine ?? "") < ($1.machine ?? "") }
    }

    /// Gives the workspaces of a machine's catalog, the first time the window shows
    /// them, the selected tabs and what the person had seen, as the layout kept them,
    /// collapses the folders that were, and selects the workspace that was selected
    /// when nothing is, also in a folder that comes back collapsed. An id the catalog
    /// no longer has is passed over.
    mutating func takeSavedView(of machine: CatalogMachine) {
        guard let index = savedCatalogViews.firstIndex(where: { $0.machine == machine.savedName }) else {
            return
        }

        let saved = savedCatalogViews.remove(at: index)
        let kept = Set(saved.collapsedFolders ?? [])

        for folder in folders where folder.id.machine == machine && kept.contains(folder.id.folder) {
            collapsedFolders.insert(folder.id)
        }

        for workspace in workspaces.indices where catalogMachine(of: workspaces[workspace]) == machine {
            for tab in workspaces[workspace].tabs.indices {
                let outcome = workspaces[workspace].tabs[tab].relay?.session.flatMap { saved.seen?[$0.name] }

                if let seen = outcome.flatMap(ProgramActivity.init(savedOutcome:)) {
                    workspaces[workspace].tabs[tab].relay?.outcomeSeenBefore = seen
                }
            }

            // The panes the split tabs had focused, apart from the history, which
            // `activePane(of:)` falls back to.
            workspaces[workspace].keptActivePanes = Set((saved.activePanes ?? []).compactMap(workspaces[workspace].tab(ofSession:)))

            let selected = workspaces[workspace].catalog.flatMap { saved.selectedTabs?[$0.workspace] }

            if let tab = workspaces[workspace].tabs.first(where: { $0.relay?.session?.name == selected }) {
                workspaces[workspace].selectedTab = tab.id
            }
        }

        if selection == nil, let selected = workspaces.first(where: { $0.catalog?.workspace == saved.selection && catalogMachine(of: $0) == machine }) {
            selection = selected.id
        }
    }

    /// How the window shows a machine's catalog now.
    func savedView(of machine: CatalogMachine) -> SavedCatalogView {
        let shown = workspaces.filter { catalogMachine(of: $0) == machine }
        var view = SavedCatalogView(machine: machine.savedName)
        var selectedTabs: [String: String] = [:]
        var activePanes: [String] = []
        var seen: [String: String] = [:]

        for workspace in shown {
            guard let ref = workspace.catalog else {
                continue
            }

            if workspace.id == selection {
                view.selection = ref.workspace
            }

            if let session = workspace.selectedTab.flatMap({ workspace.tabs[id: $0] })?.relay?.session {
                selectedTabs[ref.workspace] = session.name
            }

            for entry in workspace.entries where entry.isSplit {
                if let session = workspace.session(of: workspace.activePane(of: entry)) {
                    activePanes.append(session)
                }
            }

            for tab in workspace.tabs {
                if let session = tab.relay?.session, let outcome = tab.seenOutcome?.savedOutcome {
                    seen[session.name] = outcome
                }
            }
        }

        view.selectedTabs = selectedTabs.isEmpty ? nil : selectedTabs
        view.activePanes = activePanes.isEmpty ? nil : activePanes
        view.seen = seen.isEmpty ? nil : seen

        let collapsed = collapsedFolders.filter { $0.machine == machine }.map(\.folder).sorted()

        view.collapsedFolders = collapsed.isEmpty ? nil : collapsed

        return view
    }
}

nonisolated extension CatalogMachine {
    /// The machine's name as a layout keeps it: `nil` for this Mac.
    var savedName: String? {
        remoteName
    }
}
