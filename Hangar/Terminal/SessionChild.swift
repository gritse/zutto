//
//  SessionChild.swift
//  Hangar
//

import Darwin

/// A session process the app started for a tab, with the app's end of the connection
/// to it.
struct SessionChild {
    /// The app's end of the process's standard input and output. A tab's client
    /// speaks the session protocol over it. A test may speak it by hand, to see what
    /// the process says last.
    let transport: DescriptorTransport

    /// The process's id.
    let pid: pid_t

    /// Ends when the process did, with how it ended. The task holds the process
    /// until then, which is what takes its end from the system.
    let ended: Task<SessionChildEnd, Never>
}
