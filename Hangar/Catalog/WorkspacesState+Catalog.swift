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

    /// The settings a workspace's tabs are changed with. A new tab on this Mac is never
    /// behind the relay: there it is the catalog's, or a shell of its own, as the
    /// window decided at its first appearance (0.6). Elsewhere every tab is a session.
    func tabsConfig(on host: WorkspaceHost) -> Config {
        host == .thisMac ? config.withoutRelay : config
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
