//
//  ShellRunning.swift
//  Hangar
//

/// What runs a tab's shell for the session side: a process on a pty, and nothing of
/// what is done with its output. `PtyShell` is the one that starts a real shell. A
/// test hands the session one that starts none, and records what it is told.
///
/// It is used from more than one place: the session's own calls come from whoever
/// holds the session, and the relay's actor writes the headless terminal's answers
/// and asks what the shell is to the system.
nonisolated protocol ShellRunning: Sendable {
    /// What the shell is to the system, or `nil` while it is not running.
    var processes: ShellProcesses? { get }

    /// Starts the shell, on a pty of the size last told with `resize(to:)`.
    ///
    /// The shell's process is made before this returns, on the thread that calls it,
    /// and not later from somewhere else. A session counts on that: it makes its
    /// descriptors where the shell is started (`SessionServer.withoutForking`), so
    /// that no shell is made between the making of a descriptor and the setting of
    /// the flag that keeps it from the shell.
    ///
    /// - Parameters:
    ///   - executable: The shell's path.
    ///   - environment: Its environment, as `NAME=value` entries.
    ///   - name: What the shell finds as its own name, in `argv[0]`.
    ///   - directory: Where it starts.
    func start(executable: String, environment: [String], name: String, directory: String)

    /// Writes bytes to the shell. Nothing happens while no shell runs.
    func write(_ bytes: ArraySlice<UInt8>)

    /// Tells the pty the size of the terminal. A shell that has not started gets
    /// this size when it does.
    func resize(to size: TerminalSize)

    /// Ends the shell and what runs in it, as closing a terminal window does.
    func end()
}
