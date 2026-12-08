//
//  ShellRelaying.swift
//  Hangar
//

import HangarRelay

/// The session side of a tab behind the relay, as the side with the window sees it: a
/// shell on a pty, and the headless terminal its output goes through.
///
/// Everything here is something one side tells the other, and nothing here is a view, a
/// pty or a terminal. So the session side can be anywhere: a tab's is reached through
/// `SessionClient`, which makes of each call a message of the session protocol, and of
/// what comes back `outputs`. Where that session runs is not said here: it is wherever
/// the client's transport reaches.
///
/// A session can go away without the window's doing: its process could not be started,
/// or is gone. `outputs` ends then, and `loss` says why.
///
/// It is called on the main actor, like everything on the side with the window, and no
/// call waits. What the session side does with a call happens elsewhere.
protocol ShellRelaying: AnyObject {
    /// What the window gets, in the order it happened. One reader takes it.
    var outputs: AsyncStream<RelayOutput> { get }

    /// Whether the shell was started and has not ended, as far as the session has
    /// said: see `processes`.
    var isRunning: Bool { get }

    /// What the shell is to the system, or `nil` while it is not running.
    ///
    /// A session that is spoken to over the protocol is not asked: this is what it
    /// said last. The session looks at its shell when the shell started, with each
    /// thing it printed and when it ended, and tells a change ahead of the output it
    /// noticed it with. So by the time the window hears that the shell ended, this
    /// is `nil`.
    ///
    /// Between two outputs this can be out of date. The session also looks by
    /// itself: a tenth of a second after the shell last started or printed, then at
    /// gaps that double up to 6.4 s, and every 6.4 s from then on while the shell
    /// runs. So a program that starts or ends without printing shows here late: by
    /// about as long again as the shell had been quiet before it, and by no more
    /// than 6.4 s. Until then this names what was there before, which may be a
    /// process that is gone, or a shell at its prompt that no longer is.
    var processes: ShellProcesses? { get }

    /// Why the session is gone, once `outputs` ended without the window letting go.
    /// `nil` otherwise: while the session is there, and after the window let go.
    var loss: SessionLoss? { get }

    /// Whether the session runs on this Mac. The processes of one that runs on
    /// another machine are that machine's: this Mac's system is never asked about
    /// them, because the same numbers name other processes here.
    var isOnThisMac: Bool { get }

    /// Whether a connection that ends without a word from the session is taken up
    /// again by the window, as a Mac's catalog's tab does once its Mac is reached
    /// again (`TabRelayPhase.reconnecting`): the tab then says nothing of it in its
    /// terminal.
    var reconnectsWhenLost: Bool { get }

    /// Starts the shell, on a pty of the size last told with `resize(to:)`.
    ///
    /// - Parameter start: What the shell is started with. What it leaves out, the
    ///   session chooses on the machine it runs on, as a window that is not on that
    ///   machine has it do.
    func start(_ start: ShellStart)

    /// Writes to the shell what the window sends it: what is typed and pasted, what the
    /// mouse does, and the answers of the window's terminal.
    func write(_ bytes: ArraySlice<UInt8>)

    /// The window's terminal has this size now.
    func resize(to size: TerminalSize)

    /// The window's terminal was styled, with these colors.
    ///
    /// - Parameter ifChanged: Whether the session takes them only when they are other
    ///   ones than it was last told. Taking colors takes back what a program set, so
    ///   a window that does not know what the session was styled with asks this way.
    func restyle(_ colors: WindowColors, ifChanged: Bool)

    /// A terminal of the window's, fresh or reset, is to show the tab from here on. A
    /// paint for it comes in `outputs`, after everything that was for the terminal
    /// before it, and what follows the paint is for the one that read it. A window that
    /// knows its size says so first, with `resize(to:)`.
    func attach()

    /// The tab has no terminal in the window from here on. `outputs` says from where,
    /// and brings nothing more to show until a terminal is attached. The shell runs
    /// on, and the session side answers what programs ask.
    func detach()

    /// Shows bytes in the terminal that the shell did not print. They come back in
    /// `outputs`, in order with what the shell prints.
    func show(_ bytes: [UInt8])

    /// Drops what a program reported about itself. `outputs` then says that no
    /// program reports a status, if one did.
    func clearProgramStatus()

    /// The window has shown this many bytes of what the shell printed, as an output
    /// said. A shell that prints faster than the window shows is held back by what was
    /// not given back yet.
    func giveBack(_ bytes: Int)

    /// Ends the shell and what runs in it, as closing a terminal window does.
    func terminate()

    /// The window lets go of the session: nothing more comes out, and `outputs` ends.
    /// It does not end the shell. Closing a tab is `terminate` and then `close`. Once a
    /// session outlives the app (issue 57), quitting is `close` alone.
    func close()
}

extension ShellRelaying {
    var reconnectsWhenLost: Bool {
        false
    }

    /// Starts the shell with everything said, as a window on the session's own
    /// machine does.
    ///
    /// - Parameters:
    ///   - executable: The shell's path.
    ///   - environment: Its environment, as `NAME=value` entries.
    ///   - name: What the shell finds as its own name, in `argv[0]`.
    ///   - directory: Where it starts.
    func start(executable: String, environment: [String], name: String, directory: String) {
        start(ShellStart(executable: executable, environment: environment, name: name, directory: directory))
    }
}
