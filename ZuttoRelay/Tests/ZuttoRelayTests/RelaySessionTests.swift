//
//  RelaySessionTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The session side with its real inbox, relay and headless terminal, and a shell that
/// is never started.
@MainActor
struct RelaySessionTests {
    /// What comes out of the session until it is closed.
    private func outputs(of session: RelaySession) async -> [RelayOutput] {
        var outputs: [RelayOutput] = []

        for await output in session.outputs {
            outputs.append(output)
        }

        return outputs
    }

    @Test func shellThatWasNeverStartedDoesNotRun() {
        let session = RelaySession()

        #expect(!session.isRunning)
        #expect(session.processes == nil)
    }

    @Test func whatTheAppShowsAndDropsComesOutInTheOrderItWasTold() async {
        // Without a clock: what a program reports comes out without a time.
        let session = RelaySession(wallClock: { nil })

        session.resize(to: TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36))
        session.show([104, 105])
        session.show(Array("\u{1B}]7501;state=working:app=test\u{07}".utf8))
        session.clearProgramStatus()
        session.show([33])

        // The relay takes what was told before the session is closed.
        var seen: [RelayOutput] = []

        for await output in session.outputs {
            seen.append(output)

            if seen.count == 5 {
                break
            }
        }

        #expect(seen == [
            .appPrinted([104, 105]),
            .appPrinted(Array("\u{1B}]7501;state=working:app=test\u{07}".utf8)),
            .programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test")]),
            .programStatusChanged([]),
            .appPrinted([33]),
        ])
    }

    /// The window's terminal goes and another comes: the session says from where
    /// there was none, and hands the next one a paint of what the tab holds by then,
    /// in the order of what it was told.
    @Test func detachingAndAttachingComeOutInTheOrderTheyWereTold() async throws {
        let session = RelaySession()

        session.resize(to: TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36))
        session.show(Array("before".utf8))
        session.detach()
        session.show(Array(" hidden".utf8))
        session.attach()
        session.show(Array(" after".utf8))

        var seen: [RelayOutput] = []

        for await output in session.outputs {
            seen.append(output)

            if seen.count == 5 {
                break
            }
        }

        guard case .painted(let paint) = try #require(seen.dropFirst(3).first) else {
            Issue.record("A paint was to come out fourth, but \(seen) did")
            return
        }

        #expect(seen.prefix(3) == [.appPrinted(Array("before".utf8)), .detached, .appPrinted(Array(" hidden".utf8))])
        #expect(seen.last == .appPrinted(Array(" after".utf8)))
        #expect(paint.size == (120, 40))
        #expect(ViewlessTerminal.painted(with: paint).screen.contains("before hidden"))
        #expect(!ViewlessTerminal.painted(with: paint).screen.contains("after"))
    }

    /// What the session is told about the shell, it tells the shell: the size also
    /// before the start, for the pty the shell starts on.
    @Test func whatIsToldAboutTheShellReachesTheShell() {
        let shell = FakeShell()
        let session = RelaySession(shell: shell)
        let size = TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36)

        session.resize(to: size)
        session.start(executable: "/bin/zsh", environment: ["TERM=xterm-256color"], name: "-zsh", directory: "/tmp")
        session.write([108, 115, 13][...])
        session.terminate()

        #expect(shell.calls == [
            .resize(size),
            .start(executable: "/bin/zsh", environment: ["TERM=xterm-256color"], name: "-zsh", directory: "/tmp"),
            .write([108, 115, 13]),
            .end,
        ])
    }

    /// A session without a shell that runs is not running, and one with is.
    @Test func sessionRunsWhileItsShellDoes() {
        let shell = FakeShell()
        let session = RelaySession(shell: shell)

        #expect(!session.isRunning)

        shell.become(ShellProcesses(shell: 500, foreground: 500))

        #expect(session.isRunning)
        #expect(session.processes == ShellProcesses(shell: 500, foreground: 500))
    }

    /// The headless terminal's answer to a question goes to the shell, and not to
    /// the window.
    @Test func answerOfTheHeadlessTerminalIsWrittenToTheShell() async {
        let inbox = RelayInbox()
        let shell = FakeShell()
        let session = RelaySession(inbox: inbox, shell: shell)

        inbox.shellPrinted(Array("\u{1B}[5n".utf8))

        for await output in session.outputs {
            #expect(output == .shellPrinted(Array("\u{1B}\\".utf8), read: 4))
            break
        }

        #expect(shell.calls == [.write(Array("\u{1B}[0n".utf8))])
    }

    /// A test plays the shell: what it prints is put into the inbox, and what it is to
    /// the system is asked of the fake. The session tells both, the processes first.
    @Test func shellPlayedThroughTheInboxComesOutWithItsProcesses() async {
        let inbox = RelayInbox()
        let shell = ShellProcesses(shell: 500, foreground: 500)
        let session = RelaySession(inbox: inbox, shell: FakeShell(processes: shell))

        inbox.shellPrinted(Array("prompt".utf8))
        inbox.put(.shellExited(code: 0))

        var seen: [RelayOutput] = []

        for await output in session.outputs {
            seen.append(output)

            if seen.count == 3 {
                break
            }
        }

        #expect(seen == [
            .processesChanged(shell),
            .shellPrinted(Array("prompt".utf8), read: 6),
            .shellExited(code: 0),
        ])
    }

    @Test func closingEndsTheOutputs() async {
        let session = RelaySession()

        session.close()

        #expect(await outputs(of: session).isEmpty)
    }

    /// Nothing waits for a shell that does not run, and nothing fails.
    @Test func sessionWithoutAShellTakesWhatItIsTold() {
        let session = RelaySession()

        session.write([108, 115][...])
        session.giveBack(2)
        session.terminate()
        session.close()

        #expect(!session.isRunning)
    }
}
