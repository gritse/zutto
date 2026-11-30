//
//  QuitReply.swift
//  Hangar
//

/// What the app answers when it is asked to quit.
nonisolated enum QuitReply: Equatable, Sendable {
    /// Quit: nothing is running, the person said yes, or the Mac is shutting down.
    case now

    /// The person is being asked. The answer follows.
    case later

    /// Carry on: another question is open, and the request to quit is ignored.
    case cancel
}
