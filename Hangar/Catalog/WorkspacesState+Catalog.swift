//
//  WorkspacesState+Catalog.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// Whether this Mac's workspaces come from its agent's catalog: the window began
    /// to mirror it at its first appearance, with `experimental-relay`, and does so for
    /// its life, whatever the setting says later.
    var usesCatalogOnThisMac: Bool {
        catalog.machines[.thisMac] != nil
    }

    /// The catalog whose workspace this is, or `nil` for one the window keeps itself.
    func catalogMachine(of workspace: Workspace) -> CatalogMachine? {
        workspace.catalog != nil && workspace.machine == nil ? .thisMac : nil
    }

    /// Whether changes to a catalog's workspace can be asked now: its agent answered.
    func canAskCatalog(of workspace: Workspace) -> Bool {
        guard let machine = catalogMachine(of: workspace) else {
            return true
        }

        return catalog.machines[machine]?.phase == .ready
    }

    /// The tabs among these that belong to a catalog and are not connected to their
    /// sessions: what runs in them is not known here (step 10 brings it), so closing
    /// them asks as if a program ran.
    func unseenCatalogTabs(_ ids: [WorkspaceTab.ID]) -> [WorkspaceTab.ID] {
        ids.filter { id in
            guard let workspace = workspaces[id: id.workspace], catalogMachine(of: workspace) != nil else {
                return false
            }

            return workspace.tabs[id: id]?.relay?.phase.isConnected == false
        }
    }
}
