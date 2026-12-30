//
//  SSHRunning.swift
//  Zutto
//

import Foundation

/// Runs the system's `ssh` for the sessions on other machines. The live one starts
/// `/usr/bin/ssh` (`SystemSSH`); a test hands in one that starts nothing (`FakeSSH`),
/// or one that runs the session program on this Mac in its place.
///
/// It is handed argument lists and nothing else: what the lists are made of is
/// `SSHCommandLine`'s to say, and there is no shell between this and `ssh`.
protocol SSHRunning: AnyObject {
    /// Runs `ssh` to its end, with nothing to read on its standard input.
    ///
    /// - Parameter timeout: How long it has to end. It is ended when it does not.
    /// - Returns: What it exited with, and what it printed.
    /// - Throws: When it could not be started, did not end in time, or was ended by
    ///   a signal.
    func run(_ arguments: [String], timeout: Duration) async throws(ProcessRunError) -> ProcessRun

    /// Runs `ssh` to its end, with `input` to read on its standard input: what a
    /// command on the machine is handed, as an image to keep there.
    func run(_ arguments: [String], input: Data, timeout: Duration) async throws(ProcessRunError) -> ProcessRun

    /// Starts `ssh` with a pipe on its standard input and one on its standard
    /// output, for a command that carries the session protocol.
    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild

    /// Starts `ssh` now, and waits for nothing: neither that it started nor how it
    /// ends. It has nothing to read and nowhere to print, and outlives the app, which
    /// is what makes it usable while the app quits.
    func spawn(_ arguments: [String])

    /// Kills the `ssh` with this process id, which it cannot refuse and after which it
    /// does nothing more. A process that is no `ssh` is left alone: the id may be
    /// another program's by now.
    func kill(_ pid: Int32)
}
