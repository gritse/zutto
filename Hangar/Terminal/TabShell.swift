//
//  TabShell.swift
//  Hangar
//

/// The shell of a tab, with the way its output reaches the tab's terminal view. The
/// tab's session asks this for everything that depends on which way that is.
///
/// The shell's pty does not show here: only what the shell is to the system, as a value.
/// So a shell can also be one that another process holds.
protocol TabShell: AnyObject {
    /// Whether the shell was started and has not ended.
    var isRunning: Bool { get }

    /// What the shell is to the system, which is asked about them for what the shell
    /// runs and where it is. `nil` while the shell is not running.
    var processes: ShellProcesses? { get }

    /// Whether a full-screen program, such as an editor, has the terminal: it draws on
    /// a screen of its own. Also when the terminal cannot tell.
    var isShowingAlternateScreen: Bool { get }

    /// Whether a program has reported its status with the status protocol and not
    /// withdrawn it.
    var hasProgramStatus: Bool { get }

    /// Receives the title a program gave the terminal.
    var onTitle: (String) -> Void { get set }

    /// Receives what the program in the terminal reports with the status protocol, OSC
    /// 7501, each time that changes. `nil` once no program reports a status.
    var onProgramStatus: (ProgramStatus?) -> Void { get set }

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

    /// Types text into the shell, as if the person had. The terminal shows it when the
    /// shell echoes it.
    func type(_ text: String)

    /// Shows text in the terminal that the shell did not print, such as a message of
    /// the app. The shell does not get it.
    func show(_ text: String)

    /// Drops what a program reported about itself with the status protocol.
    func clearProgramStatus()

    /// Nothing is reported from now on: the tab is gone.
    func stopReporting()

    /// Ends the shell and what runs in it, as closing a terminal window does.
    func terminate()
}
