//
//  TerminalRelay.swift
//  Hangar
//

/// Stands between a tab's shell and its window, off the main actor: everything the shell
/// prints is read by a headless terminal first, which answers the questions programs ask,
/// and only then goes on to the window.
///
/// This is what a session process will do once tabs outlive the app (issue 59). Here it
/// runs inside the app, so that relaying between two terminals is tested without a
/// second process.
///
/// One task runs the relay, and takes one input at a time, so everything comes out in
/// the order it was put into the inbox.
///
/// What it tells about the shell's processes, and when it looks at them, is in
/// `TerminalRelay+Processes.swift`, which is why what that file keeps here is not
/// private.
actor TerminalRelay {
    private let screen = RelayScreen()

    /// What the shell is to the system, as the window was last told.
    var toldProcesses: ShellProcesses?

    /// How long the shell has to print nothing before it is looked at once more.
    /// Long enough for a shell to have started the program it was told to run, and
    /// short enough that the window knows of the program before the person can do
    /// much about it.
    let quietTime: Duration

    /// When the shell last printed, while a look at it is still due.
    var lastPrinted: ContinuousClock.Instant?

    /// The one task that waits for the shell to go quiet, while one does.
    var quietCheck: Task<Void, Never>?

    init(quietTime: Duration = .milliseconds(100)) {
        self.quietTime = quietTime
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
            // Before the input's own output: the end of the shell then comes after
            // the news that it does not run.
            if input.isNewsOfTheShell, let change = noteProcesses(processes()) {
                emit(change)
            }

            let (outputs, answers) = take(input)

            if !answers.isEmpty {
                answer(answers)
            }

            for output in outputs {
                emit(output)
            }

            if case .shellPrinted = input {
                lookAgainOnceQuiet(inbox)
            }
        }

        quietCheck?.cancel()
    }

    /// Takes one input.
    ///
    /// - Returns: What the window gets of it, in order, and what the headless terminal
    ///   answered to the shell. What the terminal learned from the input, such as a
    ///   title, comes after the input's own output.
    func take(_ input: RelayInput) -> (outputs: [RelayOutput], answers: [UInt8]) {
        let (output, answers) = pass(input)
        var outputs: [RelayOutput] = []

        if let output {
            outputs.append(output)
        }

        return (outputs + screen.takeNews(), answers)
    }

    /// Hands one input to the headless terminal.
    ///
    /// - Returns: The input's own output for the window, if it has one, and what the
    ///   headless terminal answered to the shell.
    private func pass(_ input: RelayInput) -> (output: RelayOutput?, answers: [UInt8]) {
        switch input {
        // Nothing for the headless terminal: `run` looks at the shell's processes.
        case .shellStarted, .shellWentQuiet:
            return (nil, [])

        case .shellPrinted(let bytes):
            let (window, answers) = screen.read(bytes[...])

            return (.shellPrinted(window, read: bytes.count), answers)

        case .appPrinted(let bytes):
            screen.show(bytes)

            return (.appPrinted(bytes), [])

        case .windowResized(let size):
            screen.resize(to: size)

            return (nil, [])

        case .windowRestyled(let colors):
            screen.restyle(colors)

            return (nil, [])

        // The paint is built here, between two inputs: it covers every input before
        // this one and none after, without a lock.
        case .windowAttached:
            return (.painted(screen.attach()), [])

        case .windowDetached:
            return (.detached, screen.detach())

        // The window hears of it as of any change to the status: `take` tells it.
        case .programStatusCleared:
            screen.clearProgramStatus()

            return (nil, [])

        case .shellFailedToStart(let reason):
            return (.shellFailedToStart(reason), [])

        case .shellExited(let code):
            screen.shellExited()

            return (.shellExited(code: code), [])
        }
    }
}
