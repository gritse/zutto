//
//  SidebarItemRow.swift
//  Zutto
//

import SwiftUI

/// A row of the sidebar: a group's header, a workspace or a folder.
///
/// The outline hands every row its view anew at each change of the store, so a row that
/// shows the same is told apart by what it draws (`==`) and left alone.
struct SidebarItemRow: View, Equatable {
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

extension SidebarItemRow {
    /// Whether the two draw the same. What they do is not compared: it is the same for a row
    /// as long as it is there.
    ///
    /// Whatever else the row is given to draw has to be compared here too: a change of it
    /// would not be shown otherwise, and nothing would tell.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row && lhs.workspaceTitle == rhs.workspaceTitle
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
