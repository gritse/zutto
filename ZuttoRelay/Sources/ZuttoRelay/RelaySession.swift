//
//  RelaySession.swift
//  Zutto
//

/// The session side of a tab behind the relay: the shell on its pty, the inbox, and the
/// relay with its headless terminal.
///
/// ```
/// shell ──► pty ──► pipe ──► inbox ──► relay (headless terminal) ──► outputs
///   ▲                                    │ answers
///   └──────────── write ◄────────────────┘
/// ```
///
/// Whoever holds this calls it from one place at a time. What it is made of crosses to
/// other threads by itself: the pipe is called on SwiftTerm's threads, and the relay
/// runs in a task of its own until the inbox is closed.
///
/// `Sendable`: everything it holds is, and is never replaced.
nonisolated final class RelaySession: Sendable {
    /// What the window gets, in the order it happened. One reader takes it.
    let outputs: AsyncStream<RelayOutput>

    private let inbox: RelayInbox
    private let shell: any ShellRunning

    /// - Parameters:
    ///   - inbox: Where the shell's output is put. A test hands in its own, and puts
    ///     in what a shell would print.
    ///   - shell: What runs the shell. Without one, a real shell on a pty, whose
    ///     output goes into the inbox. A test hands in one that starts nothing.
    ///   - wallClock: Says the moment by the machine's wall clock, in milliseconds
    ///     since 1970, or `nil` when it is not known: when a state of what a program
    ///     reports began, as the session's watchers are told it
    ///     (`RelayProgramStatus.entered`). A test hands in its own.
    init(
        inbox: RelayInbox = RelayInbox(),
        shell: (any ShellRunning)? = nil,
        wallClock: @escaping @Sendable () -> Int? = Platform.wallClockMilliseconds
    ) {
        let shell = shell ?? PtyShell(inbox: inbox)
        let (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)
        let relay = TerminalRelay()

        self.inbox = inbox
        self.shell = shell
        self.outputs = outputs

        // The shell is asked what it is to the system in the relay's actor, with each
        // piece of news of it, in order with the output.
        Task {
            await relay.run(inbox, processes: { shell.processes }, wallClock: wallClock) { answers in
                shell.write(answers[...])
            } emit: { output in
                continuation.yield(output)
            }

            continuation.finish()
        }
    }

    deinit {
        // Ends the relay's task, should the tab go without `close`.
        inbox.close()
    }

    var isRunning: Bool {
        shell.processes != nil
    }

    var processes: ShellProcesses? {
        shell.processes
    }

    func start(executable: String, environment: [String], name: String, directory: String) {
        shell.start(executable: executable, environment: environment, name: name, directory: directory)

        // A shell that prints nothing at first has a process all the same, which the
        // window is told now and not with the first prompt.
        inbox.put(.shellStarted)
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        shell.write(bytes)
    }

    func resize(to size: TerminalSize) {
        inbox.put(.windowResized(size))
        shell.resize(to: size)
    }

    /// - Parameter ifChanged: Whether the colors are taken only when they are other
    ///   ones than the session was last told.
    func restyle(_ colors: WindowColors, ifChanged: Bool = false) {
        inbox.put(.windowRestyled(colors, ifChanged: ifChanged))
    }

    /// The window that connects next takes this many bytes of pictures with a paint, and
    /// reads with SwiftTerm, or not.
    func windowTakesPictures(_ bytes: Int, isSwiftTerm: Bool) {
        inbox.put(.windowTakesPictures(bytes, isSwiftTerm: isSwiftTerm))
    }

    /// A window connected to the session: it is told what the shell is to the system.
    /// A session starts as one that has a window, so whoever holds it without a
    /// connection in between, as a test does, says neither this nor the next.
    func windowConnected() {
        inbox.put(.windowConnected)
    }

    /// The window's connection ended. The shell runs on, the headless terminal
    /// answers what programs ask, and nothing reads `outputs` for a window until one
    /// connects.
    func windowDisconnected() {
        inbox.put(.windowDisconnected)
    }

    func attach() {
        inbox.put(.windowAttached)
    }

    func detach() {
        inbox.put(.windowDetached)
    }

    func show(_ bytes: [UInt8]) {
        inbox.put(.appPrinted(bytes))
    }

    func clearProgramStatus() {
        inbox.put(.programStatusCleared)
    }

    /// The window has shown this many bytes of what the shell printed.
    func giveBack(_ bytes: Int) {
        inbox.giveBack(bytes)
    }

    /// Ends the shell and what runs in it, as closing a terminal window does.
    func terminate() {
        shell.end()
    }

    /// Nothing more comes out, and `outputs` ends. The shell is not ended by this.
    func close() {
        inbox.close()
    }
}
