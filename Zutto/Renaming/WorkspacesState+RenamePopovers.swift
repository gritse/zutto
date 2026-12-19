//
//  WorkspacesState+RenamePopovers.swift
//  Zutto
//

// The rename popovers that are up, which have the keyboard though SwiftUI leaves the
// window key: counted by what each renames, from the popover's `renameBegan` to its
// `renameEnded`, so that one reopened before the first said it went, or two that
// overlap, leave none forgotten; and one whose anchor is not on screen any more does
// not count, as SwiftUI may not say that a popover went with its anchor: a tab's while
// its workspace is not the selected one or its strip is hidden, or the tab is gone, a
// workspace's while it is out of sight or gone.

nonisolated extension WorkspacesState {
    /// Whether a rename popover is up whose tab or workspace is on screen.
    var isRenaming: Bool {
        renamePopovers.keys.contains { owner in
            switch owner {
            case .tab(let tab):
                tab.workspace == selection && showsTabStrip && selectedWorkspace?.tabs[id: tab] != nil

            case .workspace(let id):
                shownWorkspaces[id: id] != nil
            }
        }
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
}
