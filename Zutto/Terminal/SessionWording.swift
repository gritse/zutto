//
//  SessionWording.swift
//  Zutto
//

/// What a session's terminal says to the person, in the words of the app it is in. The
/// shell (`SessionShell`) knows when each is said and writes it into the terminal, and
/// words nothing itself.
public struct SessionWording {
    /// What the terminal says when its session is gone, for why.
    var lost: (SessionLoss) -> String

    /// What it says when the shell could not be started, for the reason the session
    /// gave.
    var shellNotStarted: (String) -> String

    public init(lost: @escaping (SessionLoss) -> String, shellNotStarted: @escaping (String) -> String) {
        self.lost = lost
        self.shellNotStarted = shellNotStarted
    }
}
