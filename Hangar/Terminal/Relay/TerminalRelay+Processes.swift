//
//  TerminalRelay+Processes.swift
//  Hangar
//

// What the shell is to the system, its process and what has the foreground of its
// terminal, as the relay tells it to the window: when it looks, and what it tells.
//
// It looks with each piece of news of the shell (`RelayInput.isNewsOfTheShell`), in the
// task that takes the inputs, so a change is told at its place in the output. And it
// looks once more when the shell has gone quiet, for the program that started after
// the last thing the shell printed.

extension TerminalRelay {
    /// Takes what the shell is to the system now.
    ///
    /// - Returns: The news of it for the window, when it is not what the window was
    ///   last told.
    func noteProcesses(_ processes: ShellProcesses?) -> RelayOutput? {
        guard processes != toldProcesses else {
            return nil
        }

        toldProcesses = processes

        return .processesChanged(processes)
    }

    /// Has the shell looked at once more, a moment after it printed for the last
    /// time: `.shellWentQuiet` is then put into the inbox, and taken in its turn. One
    /// task waits, however much the shell prints meanwhile.
    func lookAgainOnceQuiet(_ inbox: RelayInbox) {
        lastPrinted = .now

        guard quietCheck == nil else {
            return
        }

        quietCheck = Task {
            if await waitForQuiet() {
                inbox.put(.shellWentQuiet)
            }

            quietCheck = nil
        }
    }

    /// Waits until the shell has printed nothing for `quietTime`. Each read meanwhile
    /// moves the moment on.
    ///
    /// - Returns: `false` when the wait was cancelled, because the relay ended.
    private func waitForQuiet() async -> Bool {
        while let lastPrinted {
            let due = lastPrinted + quietTime

            guard ContinuousClock.now < due else {
                self.lastPrinted = nil

                return true
            }

            do {
                try await Task.sleep(until: due, clock: .continuous)
            } catch {
                return false
            }
        }

        return false
    }
}
