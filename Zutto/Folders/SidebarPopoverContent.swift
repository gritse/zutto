//
//  SidebarPopoverContent.swift
//  Zutto
//

import SwiftUI

/// What the popover beside a row of the sidebar shows: the name of a workspace or a folder
/// to change, or a workspace's icon and colour. The window is told while a name's is up, as
/// that has the keyboard.
struct SidebarPopoverContent: View {
    let popover: SidebarPopover

    /// The row it is of, or `nil` once that is gone, when it closes.
    let row: SidebarRow?

    /// What a workspace is called after while the person has not named it.
    let workspaceTitle: WorkspaceTitle

    let send: (WorkspacesAction) -> Void

    var body: some View {
        switch (popover, row) {
        case (.rename, .item(.workspace(let workspace))):
            RenamePopover(
                text: workspace.name ?? "",
                placeholder: workspace.automaticName(following: workspaceTitle)
            ) {
                send(.workspace(workspace.id, .rename($0)))
            }
            .onAppear {
                send(.workspace(workspace.id, .renameBegan))
            }
            .onDisappear {
                send(.workspace(workspace.id, .renameEnded))
            }

        case (.rename, .item(.folder(let folder))):
            RenamePopover(text: folder.name, placeholder: folder.name) {
                send(.folder(folder.id, .rename($0)))
            }
            .onAppear {
                send(.folder(folder.id, .renameBegan))
            }
            .onDisappear {
                send(.folder(folder.id, .renameEnded))
            }

        case (.icon, .item(.workspace(let workspace))):
            WorkspaceIconPopover(
                icon: workspace.icon,
                color: workspace.color,
                chooseIcon: { send(.workspace(workspace.id, .iconPicked($0))) },
                chooseColor: { send(.workspace(workspace.id, .colorPicked($0))) },
                reset: { send(.workspace(workspace.id, .iconReset)) }
            )

        default:
            EmptyView()
        }
    }
}

#Preview("Name") {
    SidebarPopoverContent(popover: .rename(.workspace(1)), row: .item(.workspace(.sample())), workspaceTitle: .tab, send: { _ in })
}

#Preview("Icon") {
    SidebarPopoverContent(popover: .icon(.workspace(1)), row: .item(.workspace(.sample())), workspaceTitle: .tab, send: { _ in })
}
