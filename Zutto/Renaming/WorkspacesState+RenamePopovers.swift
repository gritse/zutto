//
//  WorkspacesState+RenamePopovers.swift
//  Zutto
//

// The rename popovers that are up, which have the keyboard though SwiftUI leaves the
// window key: counted by the tab, workspace or folder each renames, from the
// popover's `renameBegan` to its `renameEnded`, so that one reopened before the first
// said it went, or two that overlap, leave none forgotten; and one whose anchor is not
// on screen any more is forgotten, as SwiftUI may not say that a popover went with
// its anchor: a tab's once its workspace is not the selected one, its strip is
// hidden, or it is no entry of the strip any more, a workspace's once it is out of
// sight or gone, a folder's once it is gone or its machine out of sight. A
// workspace's and a folder's are forgotten too when the sidebar's list is made anew,
// as their rows go with it.

nonisolated extension WorkspacesState {
    /// Whether a rename popover is up whose tab, workspace or folder is on screen.
    var isRenaming: Bool {
        renamePopovers.keys.contains(where: isOnScreen)
    }

    /// A rename popover came up.
    mutating func renamePopoverBegan(for owner: RenamePopoverOwner) {
        renamePopovers[owner, default: 0] += 1
    }

    /// A rename popover went away.
    mutating func renamePopoverEnded(for owner: RenamePopoverOwner) {
        let count = (renamePopovers[owner] ?? 0) - 1

        renamePopovers[owner] = count > 0 ? count : nil
    }

    /// Forgets the popovers whose anchor is not on screen any more, a tab, a workspace
    /// or a folder, so that one whose going SwiftUI did not say does not count again
    /// once its anchor is back. Called after every action; a `renameEnded` that comes
    /// later changes nothing.
    mutating func forgetRenamePopoversOffScreen() {
        guard !renamePopovers.isEmpty else {
            return
        }

        renamePopovers = renamePopovers.filter { isOnScreen($0.key) }
    }

    /// Forgets the popovers of the sidebar's list, a workspace's and a folder's, as the
    /// list was made anew (`SidebarListID`), and its rows with them: SwiftUI may not say
    /// that they went. Whether any was up.
    mutating func forgetRenamePopoversOfTheList() -> Bool {
        let before = renamePopovers.count

        renamePopovers = renamePopovers.filter { owner, _ in
            if case .tab = owner { true } else { false }
        }

        return renamePopovers.count != before
    }

    /// Whether what a rename popover renames is on screen, where its anchor is: a tab
    /// that is an entry of the selected workspace's strip while the strip shows, or a
    /// workspace in sight.
    private func isOnScreen(_ owner: RenamePopoverOwner) -> Bool {
        switch owner {
        case .tab(let tab):
            tab.workspace == selection && showsTabStrip && selectedWorkspace?.entries.contains { $0.id == tab } == true

        case .workspace(let id):
            shownWorkspaces[id: id] != nil

        case .folder(let id):
            isOnScreen(id)
        }
    }
}
