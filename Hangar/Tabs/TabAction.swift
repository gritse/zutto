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
}
