//
//  SessionServerEvent.swift
//  Hangar
//

/// What happens to a session that decides how long it lives, as its server tells
/// whoever runs it: the server knows when a window is there and when the shell runs,
/// and a session process ends by what both say (`SessionLifetime`). Nobody asks the
/// server, or the shell, over and over.
nonisolated enum SessionServerEvent: Equatable, Sendable {
    /// A window connected and said `hello`: the session has a window.
    case windowConnected

    /// A connection ended, however it did, also one whose window never said `hello`:
    /// the session has no window. Not told of a window that another one replaced at
    /// its `hello`: the session has a window all along, and one whose shell ended
    /// is not ended by a newcomer.
    case windowGone

    /// A window had the shell started.
    case shellStarted

    /// The shell ended, or could not be started.
    case shellEnded
}
