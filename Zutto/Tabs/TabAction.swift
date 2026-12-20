//
//  TabAction.swift
//  Zutto
//

/// What the person does to one tab, in the tab strip.
nonisolated enum TabAction: Equatable, Sendable {
    case select

    /// The person named the tab. An empty name turns it back into an unnamed tab.
    case rename(String)

    /// The rename popover came up: it has the keyboard until it goes away.
    case renameBegan

    /// The rename popover went away, however the renaming ended. The keyboard goes back
    /// to the terminal of the selected tab.
    case renameEnded

    /// The person asked to close the tab. A tab with a running process is confirmed first.
    case closeRequested

    /// The person clicked a pane that shows no terminal: the pane is focused, while it
    /// is on screen, and given the keyboard.
    case focusRequested

    /// The pointer moved over the pane, as SwiftUI's continuous hover says, to another
    /// place than the last one seen there: not an event said again at a place it did
    /// not leave (`PointerTrack`). With `focus-follows-mouse` the window
    /// focuses it as `focusRequested` does, when nothing else holds the keyboard
    /// (`focusFollowsPointer(into:)`), as Ghostty does.
    case pointerMoved

    /// Move Pane: the pane swapped with the one that borders it on that side, or put
    /// along that whole side of the tab.
    case movePane(PaneDirection)

    /// Move Pane to New Tab: the pane taken out of its split.
    case movePaneToNewTab

    /// Unsplit All: every pane of the tab's split a tab of its own.
    case unsplitAll

    /// Merge with ▸: another entry's panes joined to this one's, on its right.
    case merge(with: WorkspaceTab.ID)

    /// The person asked for a new pane beside this one, which shares its room: the two
    /// are a split, or the split it was in has one pane more. Only a catalog's tab
    /// can, in a split of fewer than the most panes.
    case split(PaneDirection)

    /// The person asked to close the strip's entry: the tab, or every pane of a split,
    /// with one question for all of them (the close button, a middle click, the
    /// strip's menu).
    case closeEntryRequested

    /// The person asked to close every tab but this one. If one of them is running a
    /// process, that is confirmed first, once for all of them.
    case closeOthersRequested

    /// The person asked to close the tabs after this one in the strip, confirmed the
    /// same way.
    case closeToTheRightRequested

    /// The person asked for a fresh terminal view for the tab, painted from its
    /// headless terminal: in place of the one it has, or for a tab that has none. Only
    /// a tab on the relay can get one. The tab changes when its terminal reports that
    /// the view is there, not now.
    case reattach

    /// The person asked to try a catalog's tab again, after it said that its session
    /// could not be reached, or that its connection was lost, or another Zutto took it:
    /// it attaches to its session again. Nothing happens for any other tab.
    case reconnect

    /// The person asked to start a catalog's tab's session again, which its agent
    /// says ended (`EndedTab`). Nothing happens for any other tab.
    case startAgain

    /// The person asked to leave the tab without a terminal view, while its shell runs
    /// on. Only a tab on the relay that has a view can. The tab changes when its
    /// terminal reports that the view is gone, not now.
    case detach
}
