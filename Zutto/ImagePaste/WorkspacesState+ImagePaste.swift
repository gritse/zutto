//
//  WorkspacesState+ImagePaste.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// Where the images pasted into the tab go: its machine, while the machine is
    /// reached (a machine's own standing, `MachineCatalog.isMachineReached`) and the tab
    /// shows its session; nowhere for a tab on this Mac. A tab that shows its session while
    /// its machine's agent is connected to anew has the shared connection: Reconnect leaves
    /// it.
    func imagePasteTarget(of id: WorkspaceTab.ID) -> ImagePasteTarget {
        guard let workspace = workspaces[id: id.workspace], let tab = workspace.tabs[id: id] else {
            return .none
        }

        switch host(of: workspace) {
        case .thisMac?:
            return .none

        // A machine not in use, which no workspace is on.
        case nil:
            return workspace.machine.map(ImagePasteTarget.notReached) ?? .none

        case .machine(let machine)?:
            let known = catalog.machines[.machine(machine.name)]

            guard known?.isMachineReached == true || known?.phase == .connecting, tab.relay?.phase == .attached else {
                return .notReached(machine.name)
            }

            return .machine(machine)
        }
    }

    /// What `imagePasteReduce` is told of the tab.
    func imagePasteContext(of id: WorkspaceTab.ID) -> ImagePasteContext {
        let tab = workspaces[id: id.workspace]?.tabs[id: id]

        return ImagePasteContext(
            target: imagePasteTarget(of: id),
            runsClaudeCode: tab?.isRunningClaudeCode ?? false,
            isShown: shownTabs.contains(id)
        )
    }

    /// Has the notes of the panes the window shows start going away, and forgets the
    /// notes of tabs that are gone. Called after every action.
    mutating func followImagePasteNotes() -> [WorkspacesEffect] {
        guard !imagePaste.notes.isEmpty else {
            return []
        }

        imagePaste.forgetTabs(notIn: Set(allTabs.map(\.id)))

        return shownTabs.flatMap { imagePaste.noteShown(in: $0) }.map(WorkspacesEffect.imagePaste)
    }
}
