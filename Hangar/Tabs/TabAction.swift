//
//  TabAction.swift
//  Hangar
//

/// What the person does to one tab, in the tab strip.
nonisolated enum TabAction: Equatable, Sendable {
    case select

    /// The person named the tab. An empty name turns it back into an unnamed tab.
    case rename(String)

    /// The rename popover went away, however the renaming ended. The keyboard goes back
    /// to the terminal of the selected tab.
    case renameEnded

    /// The person asked to close the tab. A tab with a running process is confirmed first.
    case closeRequested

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

    /// The person asked to try a tab on another machine again, after it said that its
    /// session could not be started or reached, or that its connection was lost. A
    /// session that may run is connected to again, and one that could not be started
    /// is started anew. Nothing happens for any other tab.
    case reconnect

    /// The person asked to start a catalog's tab's session again, which its agent
    /// says ended (`EndedTab`). Nothing happens for any other tab.
    case startAgain

    /// The person asked to leave the tab without a terminal view, while its shell runs
    /// on. Only a tab on the relay that has a view can. The tab changes when its
    /// terminal reports that the view is gone, not now.
    case detach
}
