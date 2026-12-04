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
    /// Where the tab is with its session and its terminal view: it has a view, has
    /// none, or its session is gone.
    var phase = TabRelayPhase.attached

    /// How many views the tab's terminal has had. A fresh one counts on, which is what
    /// tells the window to read the tab's terminal again.
    var viewCount = 1
}
