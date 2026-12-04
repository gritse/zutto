//
//  SessionTimes.swift
//  Hangar
//

/// How long a session waits for what decides its life, unless a test says otherwise.
nonisolated struct SessionTimes: Sendable {
    /// How long a first window has to come before a session without a shell ends:
    /// whoever started it is gone.
    var firstWindow = Duration.seconds(30)

    /// How often a session without a window looks whether its socket's file is still
    /// there, and how late a look may come: several sessions can so be woken at once.
    var socketCheck = Duration.seconds(30)
    var socketCheckTolerance = Duration.seconds(10)

    /// How long what was sent to the window last has to leave before it is given up.
    var drain = Duration.seconds(5)

    /// How long the shell has to end: the three seconds it has after the hangup
    /// before it is killed, the five SwiftTerm then reads what it left, and a margin.
    var shell = Duration.seconds(10)

    static let usual = SessionTimes()
}
