//
//  SessionEnding.swift
//  Hangar
//

/// How a session came to be done, which decides how it comes to its end
/// (`SessionProcess+Ending.swift`).
nonisolated enum SessionEnding: Sendable {
    /// It has neither a shell that runs nor a window.
    case done(SessionLifetime.End)

    /// It was told to end, with SIGTERM.
    case terminated

    /// Nothing more can happen to it: what it was told through has ended.
    case nothingMoreHappens
}
