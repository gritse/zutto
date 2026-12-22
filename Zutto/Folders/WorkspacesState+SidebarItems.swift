//
//  WorkspacesState+SidebarItems.swift
//  Zutto
//

import ZuttoRelay

nonisolated extension WorkspacesState {
    /// What a group of the sidebar has at its top level, its folders with what is in
    /// them, in the catalog's order. A workspace the catalog does not have comes last, so
    /// that none is out of sight. A group that is no catalog's, This Mac's in the old
    /// view, has its workspaces as the window has them.
    ///
    /// - Parameter own: The group's workspaces that are shown.
    func sidebarItems(of section: SidebarSection.ID, among own: [Workspace]) -> [SidebarItem] {
        guard let machine = catalogMachine(ofSection: section), let view = catalog.machines[machine]?.view else {
            return own.map(SidebarItem.workspace)
        }

        let siblings = Dictionary(grouping: view.items, by: \.parent)
        let canChange = catalogAnswers(on: machine)
        let takesNewWorkspaces = catalogTakesAWorkspace(on: machine)
        var others = own

        func items(in parent: String?) -> [SidebarItem] {
            let here = siblings[parent] ?? []

            return here.enumerated().compactMap { index, item in
                switch item {
                case .workspace(let workspace):
                    guard let place = others.firstIndex(where: { $0.catalog?.workspace == workspace.id }) else {
                        return nil
                    }

                    return .workspace(others.remove(at: place))

                case .folder(let folder):
                    let id = WorkspaceFolder.ID(machine: machine, folder: folder.id)

                    return .folder(
                        SidebarFolder(
                            id: id,
                            name: folder.name,
                            items: items(in: folder.id),
                            isExpanded: !collapsedFolders.contains(id),
                            canChange: canChange,
                            takesNewWorkspaces: takesNewWorkspaces,
                            canMoveUp: canChange && index > 0,
                            canMoveDown: canChange && index < here.count - 1
                        )
                    )
                }
            }
        }

        return items(in: nil) + others.map(SidebarItem.workspace)
    }
}
