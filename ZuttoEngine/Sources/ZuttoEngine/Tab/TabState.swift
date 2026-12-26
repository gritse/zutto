//
//  TabState.swift
//  ZuttoEngine
//

/// The one open tab, and the surfaces that are in sight.
///
/// A tab is open while a surface that shows it is in sight, and one tab is open at a
/// time: the tab of the surface that came into sight last. Only the open tab has a
/// connection to its session.
nonisolated struct TabState: Equatable, Sendable {
    /// The surfaces in sight, in the order they came into it. The last one has the
    /// terminal.
    var surfaces: [TabSurface] = []

    /// The open tab, or `nil` while no surface is in sight.
    var open: OpenTab?

    /// How many attaches were asked for in this run: each has its number, a client
    /// and an asker of its own, and what an earlier one still reports is dropped by
    /// its number.
    var attaches = 0

    /// What was typed or sent into a tab just before its connection went, and may
    /// not have arrived, by tab, and in it by the attach that said so (`TabDoubt`):
    /// kept while the tab's surface is out of sight too, until the person dealt
    /// with it or the tab is gone.
    var doubts: [WorkspaceTab.ID: TabDoubt] = [:]

    /// The attaches that were let go of with something typed that is not settled,
    /// whose machine is asked how their program ended: each is answered within
    /// twice `TabTimes.ending` and a proof's time, and when the app is left before
    /// that, with its link's end at the latest. An app that is left gives its time
    /// back only behind these answers, so that what they say is in the state before
    /// it is halted.
    var asked: Set<Int> = []

    /// The surface that has the terminal.
    var host: Int? {
        surfaces.last?.id
    }
}
