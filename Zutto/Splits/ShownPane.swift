//
//  ShownPane.swift
//  Zutto
//

import CoreGraphics

/// One pane on screen: its tab, where it is and what it shows.
nonisolated struct ShownPane: Identifiable, Equatable, Sendable {
    /// The pane's tab.
    let id: WorkspaceTab.ID

    /// Its room in the unit square of the pane area.
    let frame: CGRect

    let content: PaneContent

    /// Whether it is drawn dimmed: not focused, in a tab of several panes.
    let isDimmed: Bool

    /// The search open in it, with its find bar, or `nil`.
    let search: TabSearch?

    /// What is said over its terminal about the images pasted into it, or `nil`.
    let imagePasteNote: ImagePasteNote?

    /// What its context menu can do for it.
    var menu: PaneMenu = .none

    /// Whether a move of the pointer over it may focus it: `focus-follows-mouse` on,
    /// and it is a pane of a split that is not focused. Otherwise its view says
    /// nothing of the pointer, so that no move runs the window's reducer.
    var followsPointer = false
}
