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
///
/// The folders are a set: which machine mirrored last, or in which order the folders
/// stand, makes no new list, so that a new tab, a colour, a rename, a workspace moved
/// into or out of a folder, or a folder moved among the others, by a drag, its menu or
/// another Zutto, keeps it, with its scroll position, its popovers and a workspace's
/// drag under way. The outline moves a folder's disclosure group in place without a
/// stray row (seen on macOS 27.2); a list made anew for it would scroll back to the top
/// at every move. Whether a folder held mid-drag while another Zutto reorders the
/// folders still drops the folder it took is not settled: the list reports offsets into
/// the folders it shows (`SidebarFolderRows`).
nonisolated struct SidebarListID: Hashable, Sendable {
    let isGrouped: Bool

    /// The folders in the window, of every machine.
    let folders: Set<WorkspaceFolder.ID>
}
