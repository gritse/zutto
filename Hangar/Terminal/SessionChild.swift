//
//  SessionChild.swift
//  Hangar
//

import Darwin

/// A session process the app started for a tab, with the window's end of the
/// connection to it.
struct SessionChild {
    /// The session side as the window has it: it speaks the session protocol to the
    /// process, over the process's standard input and output.
    let client: SessionClient

    /// The process's id.
    let pid: pid_t

    /// Ends when the process did, with how it ended. The task holds the process
    /// until then, which is what takes its end from the system.
    let ended: Task<SessionChildEnd, Never>
}
