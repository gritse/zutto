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
/// One task runs the relay, and takes one input at a time: the next is taken when the
/// window has what came of the one before. So everything reaches the window in the
/// order it was put into the inbox.
actor TerminalRelay {
    private let screen = RelayScreen()

    /// Takes what is put into the inbox, until the inbox is closed or the task that
    /// runs this is cancelled.
    ///
    /// - Parameters:
    ///   - inbox: Where the shell's output, and what happens to the window, is put.
    ///   - answer: Sends the headless terminal's answers to the shell. It is called
    ///     here, off the main actor, so that an answer does not wait for the window.
    ///   - show: Hands the window what it gets, on the main actor.
    func run(
        _ inbox: RelayInbox,
        answer: @Sendable ([UInt8]) -> Void,
        show: @MainActor @Sendable (RelayOutput) -> Void
    ) async {
        for await input in inbox.inputs {
            let (output, answers) = take(input)

            if !answers.isEmpty {
                answer(answers)
            }

            if let output {
                await show(output)
            }

            inbox.taken(input)
        }
    }

    /// Takes one input.
    ///
    /// - Returns: What the window gets of it, if anything, and what the headless
    ///   terminal answered to the shell.
    func take(_ input: RelayInput) -> (output: RelayOutput?, answers: [UInt8]) {
        switch input {
        case .shellPrinted(let bytes):
            let (window, answers) = screen.read(bytes[...])

            return (.shellPrinted(window), answers)

        case .appPrinted(let bytes):
            screen.show(bytes)

            return (.appPrinted(bytes), [])

        case .windowResized(let cols, let rows):
            screen.resize(cols: cols, rows: rows)

            return (nil, [])

        case .windowChanged(let facts):
            screen.apply(facts)

            return (nil, [])

        case .programStatusCleared:
            screen.clearProgramStatus()

            return (nil, [])

        case .shellExited(let code):
            screen.shellExited()

            return (.shellExited(code: code), [])
        }
    }
}
