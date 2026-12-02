//
//  TabShell.swift
//  Hangar
//

import SwiftTerm

/// The shell of a tab, with the way its output reaches the tab's terminal view. The
/// tab's session asks this for everything that depends on which way that is.
protocol TabShell: AnyObject {
    /// The shell's process and its pty, which the system is asked about for what the
    /// shell is running. It is there before the shell is started, and not running then.
    var process: LocalProcess? { get }

    /// Receives the title a program gave the terminal.
    var onTitle: (String) -> Void { get set }

    /// Receives what programs report with the status protocol, OSC 7501.
    var onProgramStatus: ([TerminalProgramStatus]) -> Void { get set }

    /// Called when the shell ended, with its exit code, or `nil` when a signal ended it.
    var onExit: (Int32?) -> Void { get set }

    /// Starts the shell on a pty of the size the terminal view has.
    ///
    /// - Parameters:
    ///   - executable: The shell's path.
    ///   - environment: Its environment, as `NAME=value` entries.
    ///   - name: What the shell finds as its own name, in `argv[0]`.
    ///   - directory: Where it starts.
    func start(executable: String, environment: [String], name: String, directory: String)

    /// Has `handler` called on the main actor each time the shell printed something,
    /// until it is replaced. `nil` ends that.
    func whenShellPrints(_ handler: (@MainActor @Sendable () -> Void)?)

    /// Shows text in the terminal that the shell did not print, such as a message of
    /// the app. The shell does not get it.
    func show(_ text: String)

    /// Drops what a program reported about itself with the status protocol.
    func clearProgramStatus()

    /// Nothing is reported from now on: the tab is gone.
    func stopReporting()

    /// Asks the shell to end, with SIGTERM.
    func terminate()
}
