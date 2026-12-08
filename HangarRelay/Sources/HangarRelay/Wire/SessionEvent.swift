//
//  SessionEvent.swift
//  Hangar
//

/// What a session tells the window of its tab, as a value: its `hello`, everything the
/// session side hands the window (`RelayOutput`), and the end it may put to the
/// connection. `SessionEvent+Frames.swift` says how each travels.
public nonisolated enum SessionEvent: Equatable, Sendable {
    /// What the session speaks. The first thing it sends.
    case hello(WireHello)

    /// What the relay hands the window, in the order it happened.
    case output(RelayOutput)

    /// The session ends the connection, for this reason. The last thing it sends.
    case closed(WireClose)

    /// Which Hangar's window is there now: its `hello`'s `hangar`, or a name the
    /// session makes up for a window that said none (`window-<n>`), and empty for no
    /// window. Told to a watcher only, when it connects and whenever a window comes,
    /// goes or replaces another. A session before this tells nothing of it, and a
    /// reader that does not know it skips it.
    case window(String)
}
