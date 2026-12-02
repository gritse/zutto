//
//  TabRelay.swift
//  Hangar
//

/// What a tab on the relay has that another tab has not: its shell is held apart from
/// its terminal view, so the view can be taken away and made anew while the shell runs.
///
/// A tab is on the relay or not from the moment it opens, and stays so: the setting is
/// read once, for each new tab. It is not kept between launches, where every tab comes
/// back with a fresh shell and a view.
nonisolated struct TabRelay: Equatable, Sendable {
    /// Whether the tab has no terminal view now. Its shell runs on, and what it prints
    /// is kept by the headless terminal until a view is attached again.
    var isDetached = false

    /// How many views the tab's terminal has had. A fresh one counts on, which is what
    /// tells the window to read the tab's terminal again.
    var viewCount = 1
}
