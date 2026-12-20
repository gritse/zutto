//
//  SidebarListID.swift
//  Zutto
//

/// What the sidebar's list is made anew for: turning grouped or plain, and a folder
/// coming or going. The outline that draws the list leaves stray copies of rows and
/// group headers behind when its structure changes in place around a folder's
/// disclosure group: a group's header inside a folder, a second header under the last
/// folder, a selected row's highlight and title drawn twice where the selection was
/// at launch, when the first mirror brought the folders in.
nonisolated struct SidebarListID: Hashable, Sendable {
    let isGrouped: Bool

    /// The folders in the window, of every machine, in their order.
    let folders: [WorkspaceFolder.ID]
}
