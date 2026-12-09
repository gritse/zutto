//
//  WorkspacesState+ImagePaste.swift
//  Hangar
//

nonisolated extension WorkspacesState {
    /// Where the images pasted into the tab go: its machine, while the machine is
    /// reached (a Mac's own standing, `MachineCatalog.isMacReached`) and the tab
    /// shows its session; nowhere for a tab on this Mac.
    func imagePasteTarget(of id: WorkspaceTab.ID) -> ImagePasteTarget {
        guard let workspace = workspaces[id: id.workspace], let tab = workspace.tabs[id: id] else {
            return .none
        }

        switch host(of: workspace) {
        case .thisMac:
            return .none

        case .unavailable(let name, _):
            return .notReached(name)

        case .machine(let machine):
            let isReached = !machine.isMac || catalog.machines[.mac(machine.name)]?.isMacReached == true

            guard isReached, tab.relay?.phase == .attached else {
                return .notReached(machine.name)
            }

            return .machine(machine)
        }
    }

    /// What the window says over the selected tab's terminal about the images pasted
    /// into it.
    var selectedImagePasteNote: ImagePasteNote? {
        selectedWorkspace?.selectedTab.flatMap { imagePaste.notes[$0] }
    }
}
