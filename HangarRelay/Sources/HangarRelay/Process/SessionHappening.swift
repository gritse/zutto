//
//  SessionHappening.swift
//  Hangar
//

/// What happens to a session, as it reaches the one place that takes it in
/// (`SessionProcess+Serving.swift`): everything arrives in one stream, one thing at a
/// time, and nothing is looked at over and over to find out.
nonisolated enum SessionHappening: Sendable {
    /// A connection may be waiting on the socket.
    case connectionWaits

    /// The server told of the session's window or its shell.
    case told(SessionServerEvent)

    /// A signal of this number arrived.
    case signalled(Int32)

    /// The time a first window has to come ran out.
    case firstWindowTimeRanOut

    /// A session without a window is due a look at its socket.
    case socketCheckDue

    /// The time a shell has to end, once it was told to, ran out.
    case shellTimeRanOut
}
