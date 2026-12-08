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

    /// Whether a window is there now: told to a watcher only, when it connects and
    /// at each change (a window that replaces another is none). A session before
    /// this tells nothing of it, and a reader that does not know it skips it.
    case window(Bool)
}
