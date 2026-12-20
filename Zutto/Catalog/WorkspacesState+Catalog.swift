//
//  WorkspacesState+Catalog.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// Whether this Mac's workspaces come from its agent's catalog: the window began
    /// to mirror it at its first appearance, with `background-sessions`, and does so for
    /// its life, whatever the setting says later.
    var usesCatalogOnThisMac: Bool {
        catalog.machines[.thisMac] != nil
    }

    /// The catalog whose workspace this is, or `nil` for one the window keeps itself:
    /// this Mac's for one without a machine, and the Mac's of its name otherwise.
    func catalogMachine(of workspace: Workspace) -> CatalogMachine? {
        guard workspace.catalog != nil else {
            return nil
        }

        return workspace.machine.map(CatalogMachine.machine) ?? .thisMac
    }

    /// The catalog whose workspaces a group of the sidebar shows, or `nil` for a
    /// group whose workspaces the window keeps itself.
    func catalogMachine(ofSection section: SidebarSection.ID) -> CatalogMachine? {
        let machine = section.machine.map(CatalogMachine.machine) ?? .thisMac

        return catalog.machines[machine] != nil ? machine : nil
    }

    /// Whether a machine's catalog can be asked for changes now: its agent answered.
    func catalogAnswers(on machine: CatalogMachine) -> Bool {
        catalog.machines[machine]?.phase == .ready
    }

    /// Whether changes to a catalog's workspace can be asked now: its agent answered.
    func canAskCatalog(of workspace: Workspace) -> Bool {
        guard let machine = catalogMachine(of: workspace) else {
            return true
        }

        return catalogAnswers(on: machine)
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
