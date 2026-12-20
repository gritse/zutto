//
//  SidebarFolder+Samples.swift
//  Zutto
//

nonisolated extension SidebarFolder {
    /// A folder of this Mac's catalog as the sidebar shows it, with a workspace for
    /// each list of signals, its tabs showing them.
    static func sample(
        id: String = "7E0F1A2B-3C4D-4E5F-8A6B-7C8D9E0F1A2B",
        name: String = "Infra",
        showing signals: [TabSignal]...,
        isExpanded: Bool = true
    ) -> SidebarFolder {
        SidebarFolder(
            id: WorkspaceFolder.sample(id: id, name: name).id,
            name: name,
            workspaces: signals.enumerated().map { index, showing in Workspace.sample(id: index + 1, showing: showing) },
            isExpanded: isExpanded
        )
    }
}
