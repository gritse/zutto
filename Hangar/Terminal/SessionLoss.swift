//
//  SessionLoss.swift
//  Hangar
//

/// Why a tab's session is gone, when the window did not let go of it.
///
/// A tab on the relay has no shell without its session, and no session inside the app
/// to fall back to. So the tab says what happened, in its terminal, and stays open for
/// the person to read it and close it. How each is worded is in `SessionLoss+Text.swift`.
nonisolated enum SessionLoss: Equatable, Sendable {
    /// No session could be started for the tab, because of this.
    case couldNotStart(SessionLaunchError)

    /// The connection to the session ended and the window had not let go: the
    /// session's process is gone, or one side sent what the other could not read.
    case connectionLost

    /// The session speaks no version of the session protocol that this app speaks.
    case otherVersion
}
