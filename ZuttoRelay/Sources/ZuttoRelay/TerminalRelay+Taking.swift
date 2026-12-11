//
//  TerminalRelay+Taking.swift
//  Zutto
//

// Taking one input: what the headless terminal does with it, and what the window gets.

extension TerminalRelay {
    /// Takes one input.
    ///
    /// - Returns: What the window gets of it, in order, and what the headless terminal
    ///   answered to the shell. What the terminal learned from the input, such as a
    ///   title, comes after the input's own output.
    func take(_ input: RelayInput) -> (outputs: [RelayOutput], answers: [UInt8]) {
        var outputs: [RelayOutput] = []

        // What the window is to get in its place cannot wait behind a paint that
        // waits: the paints come first, one for each attach that waited.
        if Self.endsAWaitToAttach(input) {
            outputs += screen.endTheWaitToAttach().map { .painted($0) }
        }

        let (own, answers) = pass(input)

        return (outputs + own + screen.takeNews(), answers)
    }

    /// Hands one input to the headless terminal.
    ///
    /// - Returns: The input's own outputs for the window, and what the headless
    ///   terminal answered to the shell.
    func pass(_ input: RelayInput) -> (outputs: [RelayOutput], answers: [UInt8]) {
        switch input {
        // Nothing for the headless terminal: `run` looks at the shell's processes.
        case .shellStarted, .lookAtShell:
            return ([], [])

        // A paint that waited for a sequence to end comes where it ended.
        case .shellPrinted(let bytes):
            let (window, answers) = screen.read(bytes[...])
            let painted = screen.takePaintsWhereTheWaitEnded().map { RelayOutput.painted($0) }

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
            return (screen.attach().map { .painted($0) }, [])

        case .windowAttachIsDue(let round):
            guard round == attachRound else {
                return ([], [])
            }

            return (screen.endTheWaitToAttach().map { .painted($0) }, [])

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
