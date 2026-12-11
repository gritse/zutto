//
//  TerminalRelay.swift
//  Zutto
//

/// Stands between a tab's shell and its window, off the main actor: everything the shell
/// prints is read by a headless terminal first, which answers the questions programs ask,
/// and only then goes on to the window.
///
/// This is what a session process does: it runs in `zutto-session`, one for each tab
/// on the relay. It runs inside the app only under tests, where relaying between two
/// terminals is so tested without a second process.
///
/// One task runs the relay, and takes one input at a time, so everything comes out in
/// the order it was put into the inbox.
///
/// What it tells about the shell's processes, and when it looks at them, is in
/// `TerminalRelay+Processes.swift`, and how long a window's terminal waits for its
/// paint in `TerminalRelay+Attaching.swift`, which is why what those files keep here
/// is not private.
actor TerminalRelay {
    let screen = RelayScreen()

    /// What the shell is to the system, as the window was last told.
    var toldProcesses: ShellProcesses?

    /// Whether a window is connected to the session, to be told what the shell is to
    /// the system. A session starts as one that has a window. While it has none, the
    /// shell is not looked at: a change that was noted then would count as told, and
    /// would have been told to nobody.
    var isWindowConnected = true

    /// How long after the shell last started or printed it is looked at again: after
    /// each of these in turn, and from then on after the last of them, over and over.
    let lookGaps: [Duration]

    /// When the shell last started or printed, while it runs and is looked at.
    var lastNews: ContinuousClock.Instant?

    /// The one task that has the shell looked at again, while one does.
    var looking: Task<Void, Never>?

    /// When that task takes its next look, and how many such tasks there were: news
    /// of the shell replaces a task whose next look is too far off.
    var nextLook: ContinuousClock.Instant?
    var lookRound = 0

    /// How long a window's terminal waits at most for its paint while the headless
    /// terminal may be in the middle of a sequence.
    let attachWait: Duration

    /// Waits that long. A test hands in a wait of its own, which it ends when it likes.
    let sleep: @Sendable (Duration) async throws -> Void

    /// The one task that ends the wait for a paint, while one does, and how many such
    /// tasks there were: only the wait of its round is ended by it.
    var attachTimer: Task<Void, Never>?
    var attachRound = 0

    /// - Parameters:
    ///   - lookGaps: How long after the shell's last news it is looked at again. A
    ///     test hands in gaps of its own.
    ///   - attachWait: How long a window's terminal waits at most for its paint.
    ///   - sleep: What waits that long.
    init(
        lookGaps: [Duration] = TerminalRelay.usualLookGaps,
        attachWait: Duration = TerminalRelay.usualAttachWait,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.lookGaps = lookGaps
        self.attachWait = attachWait
        self.sleep = sleep
    }

    /// Takes what is put into the inbox, until the inbox is closed or the task that
    /// runs this is cancelled.
    ///
    /// - Parameters:
    ///   - inbox: Where the shell's output, and what happens to the window, is put.
    ///   - processes: Asks what the shell is to the system now. It is called here,
    ///     with each piece of news of the shell, so that a change is told at its
    ///     place in the output.
    ///   - answer: Sends the headless terminal's answers to the shell. It is called
    ///     here, off the main actor, so that an answer does not wait for the window.
    ///   - emit: Hands on what the window gets.
    func run(
        _ inbox: RelayInbox,
        processes: @Sendable () -> ShellProcesses? = { nil },
        answer: @Sendable ([UInt8]) -> Void,
        emit: @Sendable (RelayOutput) -> Void
    ) async {
        for await input in inbox.inputs {
            noteConnection(input)

            // Before the input's own output: the end of the shell then comes after
            // the news that it does not run.
            if input.isNewsOfTheShell, isWindowConnected {
                let shell = processes()

                if let news = noteProcesses(shell, forAWindowThatConnected: input == .windowConnected) {
                    emit(news)
                }

                keepLooking(after: input, isRunning: shell != nil, inbox)
            }

            let (outputs, answers) = take(input)

            if !answers.isEmpty {
                answer(answers)
            }

            for output in outputs {
                emit(output)
            }

            boundTheWaitToAttach(inbox)
        }

        looking?.cancel()
        attachTimer?.cancel()
    }

    /// Takes one input.
    ///
    /// - Returns: What the window gets of it, in order, and what the headless terminal
    ///   answered to the shell. What the terminal learned from the input, such as a
    ///   title, comes after the input's own output.
    func take(_ input: RelayInput) -> (outputs: [RelayOutput], answers: [UInt8]) {
        var outputs: [RelayOutput] = []

        // What the window is to get in its place cannot wait behind a paint that
        // waits: the paint comes first.
        if Self.endsAWaitToAttach(input), let paint = screen.endTheWaitToAttach() {
            outputs.append(.painted(paint))
        }

        let (own, answers) = pass(input)

        return (outputs + own + screen.takeNews(), answers)
    }

    /// Hands one input to the headless terminal.
    ///
    /// - Returns: The input's own outputs for the window, and what the headless
    ///   terminal answered to the shell.
    private func pass(_ input: RelayInput) -> (outputs: [RelayOutput], answers: [UInt8]) {
        switch input {
        // Nothing for the headless terminal: `run` looks at the shell's processes.
        case .shellStarted, .lookAtShell:
            return ([], [])

        // A paint that waited for a sequence to end comes where it ended.
        case .shellPrinted(let bytes):
            let (window, answers) = screen.read(bytes[...])
            let painted = screen.takePaintWhereTheWaitEnded().map { [RelayOutput.painted($0)] } ?? []

            return (painted + [.shellPrinted(window, read: bytes.count)], answers)

        case .appPrinted(let bytes):
            screen.show(bytes)

            return ([.appPrinted(bytes)], [])

        case .windowResized(let size):
            screen.resize(to: size)

            return ([], [])

        case .windowRestyled(let colors, let ifChanged):
            return ([], screen.restyle(colors, ifChanged: ifChanged))

        // The paint is built here, between two inputs: it covers every input before
        // this one and none after, without a lock. It may wait for a sequence the
        // headless terminal is in the middle of to end.
        case .windowAttached:
            return (screen.attach().map { [.painted($0)] } ?? [], [])

        case .windowAttachIsDue(let round):
            guard round == attachRound, let paint = screen.endTheWaitToAttach() else {
                return ([], [])
            }

            return ([.painted(paint)], [])

        case .windowDetached, .windowDisconnected:
            return ([.detached], screen.detach())

        // Nothing for the headless terminal: `run` tells the shell's processes.
        case .windowConnected:
            return ([], [])

        // The window hears of it as of any change to the status: `take` tells it.
        case .programStatusCleared:
            screen.clearProgramStatus()

            return ([], [])

        case .shellFailedToStart(let reason):
            return ([.shellFailedToStart(reason)], [])

        case .shellExited(let code):
            screen.shellExited()

            return ([.shellExited(code: code)], [])
        }
    }
}
