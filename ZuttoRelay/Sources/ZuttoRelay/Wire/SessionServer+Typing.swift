//
//  SessionServer+Typing.swift
//  Zutto
//

// A line the session types into a shell it started by itself, once the shell shows
// its first prompt: the command that resumes a Claude Code session, or that starts
// a listed program again, which Zutto Agent hands a holder it restarts
// (`HolderShell.input`).
//
// A shell does not say when it is ready. It is taken to be at its prompt when it has
// printed something and then nothing more for a while, the prompt being the last
// thing it prints, and the terminal's foreground group is the shell's own: a program
// that took the terminal meanwhile, one the person's start-up files run, is never
// typed into. That is the app's wait for a tab it brings back (`FirstPromptWait`),
// here where the shell's output passes whether a window is there or not. At the last
// chance, with a program still in front, the line is given up and the log says so.
//
// The line is on the holder's command line, which every process of the Mac can
// read: it is never a secret, only a command such as `claude --resume <id>`, or a
// listed program with the arguments its own command line showed already.

/// What the shell is to be typed, and the two waits that end in typing it.
nonisolated struct ShellTyping: Sendable {
    /// How long the shell has to print nothing, after it printed, to be at its prompt.
    static let quietTime = Duration.milliseconds(400)

    /// How long after the start the line is typed at the latest, unless a test says
    /// otherwise (`SessionServer.typingLastChance`).
    static let lastChance = Duration.seconds(5)

    let bytes: [UInt8]

    /// Runs out when the shell printed nothing more for the quiet time.
    var quiet: Task<Void, Never>?

    /// Runs out at the last chance.
    let deadline: Task<Void, Never>

    func cancel() {
        quiet?.cancel()
        deadline.cancel()
    }
}

extension SessionServer {
    /// Types a line, and a return, into the shell once it shows its first prompt.
    func type(_ input: String) {
        typing?.cancel()
        typing = ShellTyping(bytes: Array(input.utf8) + [0x0D], deadline: typeLater(after: typingLastChance, isLastChance: true))
    }

    /// The shell printed: the wait for its prompt starts again. It ended: nothing is
    /// typed.
    func noteForTyping(_ output: RelayOutput) {
        guard typing != nil else {
            return
        }

        switch output {
        case .shellPrinted:
            typing?.quiet?.cancel()
            typing?.quiet = typeLater(after: ShellTyping.quietTime, isLastChance: false)

        case .shellExited, .shellFailedToStart:
            typing?.cancel()
            typing = nil

        default:
            break
        }
    }

    private func typeLater(after delay: Duration, isLastChance: Bool) -> Task<Void, Never> {
        Task { [weak self] in
            try? await Task.sleep(for: delay)

            // Cancelled: the shell printed again, or the line was typed.
            guard !Task.isCancelled else {
                return
            }

            await self?.typeNow(isLastChance: isLastChance)
        }
    }

    /// Types the line when the shell has the terminal; waits on otherwise, up to the
    /// last chance, where it gives the line up.
    private func typeNow(isLastChance: Bool) {
        guard let typing else {
            return
        }

        guard let processes = session.processes, processes.shell > 0, processes.foreground == processes.shell else {
            if isLastChance {
                typing.cancel()
                self.typing = nil
                log.error("The line the session was handed was not typed: a program other than the shell has the terminal")
            }

            return
        }

        typing.cancel()
        self.typing = nil
        session.write(typing.bytes[...])
        log.notice("The line the session was handed was typed into its shell")
    }
}
