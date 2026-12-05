//
//  SessionChild.swift
//  Hangar
//

import Darwin

/// A program the app started to carry the session protocol on its standard input and
/// output, with the app's ends of the two pipes to it (`SessionBridgeLauncher`).
///
/// The descriptors are whoever's takes them: a client speaks the session protocol
/// over a transport made of the two, which owns and closes them. A test may
/// read and write them by hand, to see what the process does when nobody reads.
nonisolated struct SessionChild: Sendable {
    /// Where what the process writes to its standard output is read.
    let reading: Int32

    /// Where what the process reads from its standard input is written.
    let writing: Int32

    /// The process's id.
    let pid: pid_t

    /// Ends when the process did, with how it ended. The task holds the process
    /// until then, which is what takes its end from the system.
    let ended: Task<SessionChildEnd, Never>

    /// Ends when the process did, with what it wrote to standard error until then.
    /// The session protocol is not there: it is where `ssh` says why it could not
    /// connect, and where `hangar-session connect` says what it found.
    let complaints: Task<String, Never>
}
