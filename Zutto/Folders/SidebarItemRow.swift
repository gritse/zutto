//
//  SidebarItemRow.swift
//  Zutto
//

import SwiftUI

/// A row of the sidebar: a group's header, a workspace or a folder.
struct SidebarItemRow: View {
    let row: SidebarRow

    /// What a workspace is called after while the person has not named it.
    let workspaceTitle: WorkspaceTitle

    /// Opens the row's rename popover.
    let rename: () -> Void

    let send: (WorkspacesAction) -> Void

    var body: some View {
        switch row {
        case .header(let section):
            MachineHeader(section: section)

        case .item(.workspace(let workspace)):
            WorkspaceRow(workspace: workspace, workspaceTitle: workspaceTitle) {
                send(.workspace(workspace.id, $0))
            }

        case .item(.folder(let folder)):
            FolderRow(folder: folder, rename: rename) {
                send(.folder(folder.id, $0))
            }
        }
    }
}

#Preview {
    VStack(alignment: .leading) {
        SidebarItemRow(row: .header(SidebarSection(id: .thisMac)), workspaceTitle: .tab, rename: {}, send: { _ in })
        SidebarItemRow(row: .item(.workspace(.sample())), workspaceTitle: .tab, rename: {}, send: { _ in })
        SidebarItemRow(row: .item(.folder(.sample())), workspaceTitle: .tab, rename: {}, send: { _ in })
    }
    .padding()
    .frame(width: 220)
}
