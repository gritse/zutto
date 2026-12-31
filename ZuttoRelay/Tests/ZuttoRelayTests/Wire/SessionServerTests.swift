//
//  SessionServerTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The session's end of the protocol serving one window, with a real session side
/// behind it and the test as the window: it sends frames by hand over a pipe in memory,
/// and plays the shell by putting into the session's inbox what a shell would print.
/// No shell is started. A session that serves one window after another is in
/// `SessionServerWindowsTests`.
///
/// Every test closes the window's end when it is done. The session here ends with its
/// one window (`SessionServer.servingOneWindow`), so nothing holds it after the test.
///
/// The tests run one after the other. Each waits by looking again every few
/// milliseconds on the main actor, and dozens of them looking at once slowed the tests
/// of other suites that count on a moment's wait there.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
@Suite(.serialized)
@MainActor
struct SessionServerTests {
    /// A served session, the window's end of its connection, the session's inbox, and
    /// the shell that starts nothing.
    private struct Served {
        let window: WirePeer
        let inbox: RelayInbox
        let shell: FakeShell
        let serving: Task<Void, Never>
    }

    /// Starts a server on a session the test holds the inbox and the shell of.
    ///
    /// - Parameters:
    ///   - limit: How many bytes of output may wait unshown.
    ///   - log: Where the server writes what happens to the connection.
    private func serve(limit: Int = 1 << 20, hello: WireHello = .current, log: LogLines = LogLines()) -> Served {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let inbox = RelayInbox(limit: limit)
        let shell = FakeShell()

        let serving = SessionServer.servingOneWindow(
            of: RelaySession(inbox: inbox, shell: shell),
            over: sessionEnd,
            hello: hello,
            log: log.log
        )

        return Served(window: WirePeer(windowEnd), inbox: inbox, shell: shell, serving: serving)
    }

    /// Says `hello` as a window of this build does, and waits for what a session
    /// answers a window that connects with: its own `hello`, and what the shell is to
    /// the system. Only from then on does the session hand that window what it has.
    private func greet(_ served: Served) async {
        served.window.send(.hello(.current))

        await waitUntil { served.window.frameCount == 2 }
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// Prints as a shell does, on a thread that waits while too much is unshown.
    ///
    /// - Returns: Whether the thread has been let go on.
    private func print(_ text: String, into inbox: RelayInbox) -> Flag {
        let released = Flag()
        let printed = bytes(text)

        Thread.detachNewThread {
            inbox.shellPrinted(printed)
            released.raise()
        }

        return released
    }

    // MARK: Hello, requests, outputs

    @Test func serverSaysHelloFirstWithoutWaitingForTheWindows() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        await waitUntil { served.window.frameCount > 0 }

        #expect(try served.window.events() == [.hello(.current)])
    }

    /// What the window asks for reaches the session in the order it was sent, and
    /// what the session has for the window comes back in the order it happened.
    @Test func requestsAreCarriedOutInOrderAndOutputsComeBackInOrder() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        await greet(served)

        served.window.send(.resize(.sample))
        served.window.send(.restyle(.sample))
        served.window.send(.show(bytes("before")))
        served.window.send(.detach)
        served.window.send(.show(bytes(" hidden")))
        served.window.send(.attach)
        served.window.send(.show(bytes(" after")))
        served.window.send(.show(bytes("\u{1B}]7501;state=working:app=test\u{07}")))
        served.window.send(.clearProgramStatus)

        await waitUntil { served.window.frameCount == 11 }

        let events = try served.window.events()

        guard case .output(.painted(let paint)) = try #require(events.dropFirst(5).first) else {
            Issue.record("A paint was to come sixth, but \(events) did")
            return
        }

        #expect(events.prefix(5) == [
            .hello(.current),
            .output(.processesChanged(nil)),
            .output(.appPrinted(bytes("before"))),
            .output(.detached),
            .output(.appPrinted(bytes(" hidden"))),
        ])
        #expect(events.suffix(4) == [
            .output(.appPrinted(bytes(" after"))),
            .output(.appPrinted(bytes("\u{1B}]7501;state=working:app=test\u{07}"))),
            .output(.programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test")])),
            .output(.programStatusChanged([])),
        ])
        #expect(paint.size == (120, 40))
        #expect(paint.fingerprint != nil)
        #expect(ViewlessTerminal.painted(with: paint).screen.contains("before hidden"))
    }

    @Test func whatTheShellPrintsAndItsEndReachTheWindowAndTheServerGoesOnServing() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.shell.become(ShellProcesses(shell: 500, foreground: 500))

        await greet(served)

        served.inbox.shellPrinted(bytes("a\u{1B}[5nb"))

        await waitUntil { served.window.frameCount == 3 }

        served.shell.become(nil)
        served.inbox.put(.shellExited(code: 3))

        await waitUntil { served.window.frameCount == 5 }

        // The message that the shell ended is shown through the session, after its end.
        served.window.send(.show(bytes("ended")))

        await waitUntil { served.window.frameCount == 6 }

        #expect(try served.window.events() == [
            .hello(.current),
            .output(.processesChanged(ShellProcesses(shell: 500, foreground: 500))),
            .output(.shellPrinted(bytes("a\u{1B}\\b"), read: 4)),
            .output(.processesChanged(nil)),
            .output(.shellExited(code: 3)),
            .output(.appPrinted(bytes("ended"))),
        ])
    }

    /// The size, the start, what is typed and the end reach the shell in the order
    /// the window sent them, and the server goes on serving after the shell was
    /// told to end.
    @Test func whatTheWindowAsksOfTheShellReachesTheShellInOrder() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send(.resize(.sample))
        served.window.send(.start(.sample))
        served.window.send(.write(bytes("ls\r")))
        served.window.send(.terminate)
        served.window.send(.show(bytes("still here")))

        await waitUntil { served.window.frameCount == 3 }

        #expect(served.shell.calls == [
            .resize(.sample),
            .start(executable: "/bin/zsh", environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"], name: "-zsh", directory: "/Users/me"),
            .write(bytes("ls\r")),
            .end,
        ])
        #expect(try served.window.events().last == .output(.appPrinted(bytes("still here"))))
    }

    /// A window on another machine names no shell: the session chooses it where it
    /// runs, with its environment, its name and the folder, and sets over that
    /// environment what the window says of its terminal.
    @Test func startThatNamesNoShellStartsTheOneTheSessionChooses() async throws {
        let log = LogLines()
        let served = serve(log: log)

        defer {
            served.window.close()
        }

        let terminal = ["TERM=xterm-256color", "TERM_PROGRAM=Zutto"]

        served.window.send(.hello(.current))
        served.window.send(.start(ShellStart(terminalEnvironment: terminal)))

        await waitUntil { !served.shell.calls.isEmpty }

        // The machine is the one the server was handed, not the one the test runs on.
        #expect(served.shell.calls == [
            .start(
                executable: "/bin/bash",
                environment: [
                    "HOME=/home/claude",
                    "LANG=C.UTF-8",
                    "LOGNAME=claude",
                    "PATH=/usr/local/bin:/usr/bin:/bin",
                    "SHELL=/bin/bash",
                    "TERM=xterm-256color",
                    "TERM_PROGRAM=Zutto",
                    "USER=claude",
                ],
                name: "-bash",
                directory: "/home/claude"
            ),
        ])
        #expect(log.lines.contains("The window named no shell: /bin/bash is started as -bash, in /home/claude"))
        #expect(!log.lines.contains { $0.contains("TERM_PROGRAM") })
    }

    /// A window on the session's own machine says all of it, and nothing is chosen
    /// or said about it.
    @Test func startThatSaysEverythingIsNotLoggedAsChosen() async throws {
        let log = LogLines()
        let served = serve(log: log)

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send(.start(.sample))

        await waitUntil { !served.shell.calls.isEmpty }

        #expect(!log.lines.contains { $0.contains("named no shell") })
    }

    /// A shell that starts without printing is told as running: the start itself is
    /// news of the shell.
    @Test func shellThatStartsSilentlyIsToldAsRunning() async throws {
        let served = serve()

        defer {
            served.window.close()
        }
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)

        await greet(served)

        served.shell.become(atPrompt)
        served.window.send(.start(.sample))

        await waitUntil { served.window.frameCount == 3 }

        #expect(try served.window.events() == [
            .hello(.current),
            .output(.processesChanged(nil)),
            .output(.processesChanged(atPrompt)),
        ])
    }

    /// The headless terminal's answer goes to the shell, as what the window types does.
    @Test func answerToAQuestionIsWrittenToTheShell() async {
        let served = serve()

        defer {
            served.window.close()
        }

        await greet(served)

        served.inbox.shellPrinted(bytes("\u{1B}[5n"))

        await waitUntil { !served.shell.calls.isEmpty }

        #expect(served.shell.calls == [.write(bytes("\u{1B}[0n"))])
    }

    // MARK: Credit

    /// With four bytes unshown the shell waits, and goes on when the window says that
    /// it has shown them.
    @Test func shellIsHeldBackUntilTheWindowGivesBackWhatItWasSent() async throws {
        let served = serve(limit: 4)

        defer {
            served.window.close()
        }

        await greet(served)

        let released = print("abcd", into: served.inbox)

        await waitUntil { served.window.frameCount == 3 }
        try await Task.sleep(for: .milliseconds(100))

        #expect(try served.window.events().last == .output(.shellPrinted(bytes("abcd"), read: 4)))
        #expect(!released.isRaised)

        served.window.send(.giveBack(4))

        await waitUntil { released.isRaised }

        #expect(released.isRaised)
    }

    /// Nothing of it travels, so no window could give it back: the server does.
    @Test func outputWhileTheTabHasNoTerminalHoldsNobodyBack() async throws {
        let served = serve(limit: 4)

        defer {
            served.window.close()
        }

        await greet(served)

        served.window.send(.detach)

        await waitUntil { served.window.frameCount == 3 }

        let released = print("abcdefgh", into: served.inbox)

        await waitUntil { released.isRaised && served.window.frameCount == 4 }

        #expect(released.isRaised)
        #expect(try served.window.events().last == .output(.shellPrinted([], read: 0)))
    }

    /// The question is four bytes, and the window gets two in its place. The other
    /// two are given back by the server at once, so the shell is not held back, and
    /// the next two bytes fill the window again until it gives back all four.
    @Test func bytesOfAnAnsweredQuestionAreGivenBackByTheServer() async throws {
        let served = serve(limit: 4)

        defer {
            served.window.close()
        }

        await greet(served)

        let asked = print("\u{1B}[5n", into: served.inbox)

        await waitUntil { asked.isRaised && served.window.frameCount == 3 }

        #expect(asked.isRaised)
        #expect(try served.window.events().last == .output(.shellPrinted(bytes("\u{1B}\\"), read: 2)))

        let printed = print("ab", into: served.inbox)

        await waitUntil { served.window.frameCount == 4 }
        try await Task.sleep(for: .milliseconds(100))

        #expect(!printed.isRaised)

        served.window.send(.giveBack(2))
        served.window.send(.giveBack(2))

        await waitUntil { printed.isRaised }

        #expect(printed.isRaised)
    }

    /// A window that gives back more than it was sent has given back what it was
    /// sent: the next four bytes hold the shell back again.
    @Test func creditBeyondWhatWasSentIsCutDownToIt() async throws {
        let served = serve(limit: 4)

        defer {
            served.window.close()
        }

        await greet(served)

        let first = print("abcd", into: served.inbox)

        await waitUntil { served.window.frameCount == 3 }

        served.window.send(.giveBack(1_000_000))

        await waitUntil { first.isRaised }

        let second = print("efgh", into: served.inbox)

        await waitUntil { served.window.frameCount == 4 }
        try await Task.sleep(for: .milliseconds(100))

        #expect(first.isRaised)
        #expect(!second.isRaised)

        served.window.send(.giveBack(4))

        await waitUntil { second.isRaised }

        #expect(second.isRaised)
    }

    /// A read can hand the window more bytes than it holds itself: the start of a
    /// sequence was kept back with the read before, and goes out with this one. The
    /// server takes back what it gave back too early, so the shell is held until
    /// the window has shown all eight bytes, and not let go after six.
    @Test func bytesThatWereHeldBackAreNotGivenBackTwice() async throws {
        let served = serve(limit: 4)

        defer {
            served.window.close()
        }

        await greet(served)

        let first = print("ab\u{1B}[", into: served.inbox)

        await waitUntil { first.isRaised && served.window.frameCount == 3 }

        #expect(try served.window.events().last == .output(.shellPrinted(bytes("ab"), read: 2)))

        let second = print("1mcd", into: served.inbox)

        await waitUntil { served.window.frameCount == 4 }

        #expect(try served.window.events().last == .output(.shellPrinted(bytes("\u{1B}[1mcd"), read: 6)))

        served.window.send(.giveBack(4))

        try await Task.sleep(for: .milliseconds(150))

        #expect(!second.isRaised)

        served.window.send(.giveBack(4))

        await waitUntil { second.isRaised }

        #expect(second.isRaised)
    }

    // MARK: What cannot be read

    /// The last frame the window got, when it is the session's end of the connection.
    private func close(of window: WirePeer) throws -> WireClose? {
        guard case .closed(let close) = try window.events().last else {
            return nil
        }

        return close
    }

    @Test func creditThatIsNotANumberEndsTheConnectionWithTheReason() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send([WireFrame(.terminal, kind: WireFrame.credit, payload: [1, 2, 3])])

        await waitUntil { served.window.hasEnded }
        await served.serving.value

        #expect(served.window.hasEnded)
        #expect(try close(of: served.window) == WireClose(reason: "protocol", message: "a credit of 3 bytes is not a number of 4 bytes"))
    }

    @Test func messageThatCannotBeReadEndsTheConnection() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        await greet(served)

        served.window.send([controlFrame(#"{"type":"resize"}"#)])
        served.window.send(.show(bytes("too late")))

        await waitUntil { served.window.hasEnded }

        #expect(try close(of: served.window)?.reason == "protocol")
        #expect(try served.window.events().count == 3)
    }

    @Test func frameAboveTheLargestSizeEndsTheConnection() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send(bytes: [1, 0, 0, 0, 0, 1, 0, 0, 1])

        await waitUntil { served.window.hasEnded }

        #expect(try close(of: served.window) == WireClose(.frameTooLarge(WireFrame.maxPayload + 1)))
    }

    /// A number out of bounds is found where the message is read, and never reaches
    /// the terminal or the pty.
    @Test func sizeThatNoWindowHasEndsTheConnectionAndReachesNoShell() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send([controlFrame(#"{"size":{"cell_height":36,"cell_width":16,"cols":1000000000,"rows":40},"type":"resize"}"#)])

        await waitUntil { served.window.hasEnded }

        #expect(try close(of: served.window) == WireClose(.malformedMessage("a terminal of 1000000000 by 40 cells is out of range")))
        #expect(served.shell.calls.isEmpty)
    }

    @Test func paletteOfAnotherCountEndsTheConnection() async throws {
        let served = serve()
        var colors = WindowColors.sample

        defer {
            served.window.close()
        }

        colors.palette.removeLast()

        served.window.send(.hello(.current))
        served.window.send(.restyle(colors))

        await waitUntil { served.window.hasEnded }

        #expect(try close(of: served.window) == WireClose(.malformedMessage("a palette of 15 colors, and not 16")))
    }

    /// The reason a session gives for ending the connection is the last frame the
    /// window gets. What the session side still has for the window by then, here
    /// the fifty things the app showed before the frame that cannot be read, is
    /// not sent after it.
    @Test func nothingIsSentAfterTheSessionEndedTheConnection() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        // One piece, so that the server reads all of it in one turn: the outputs of
        // the fifty come out only after the bad frame was read.
        let shows = (1...50).flatMap { WindowRequest.show(bytes("line \($0)\r\n")).frames }
        let bad = WireFrame(.terminal, kind: WireFrame.credit, payload: [1, 2, 3])

        served.window.send(WindowRequest.hello(.current).frames + shows + [bad])

        await waitUntil { served.window.hasEnded }
        await served.serving.value

        let frames = served.window.frames

        #expect(frames.count == 2)
        #expect(frames.last?.kind == WireFrame.close)
        #expect(try close(of: served.window) == WireClose(.malformedCredit(3)))
    }

    /// Whatever comes before the window's `hello`, known or not, is out of place.
    @Test(arguments: [
        WindowRequest.attach.frames,
        WindowRequest.show([65]).frames,
        [controlFrame(#"{"type":"news"}"#)],
        [WireFrame(channel: 9, kind: 0, payload: [])],
    ])
    func somethingBeforeTheWindowsHelloEndsTheConnection(frames: [WireFrame]) async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(frames)
        served.window.send(.hello(.current))

        await waitUntil { served.window.hasEnded }

        #expect(try close(of: served.window) == WireClose(.helloExpected))
    }

    @Test func secondHelloEndsTheConnection() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send(.hello(.current))

        await waitUntil { served.window.hasEnded }

        #expect(try close(of: served.window) == WireClose(.helloRepeated))
    }

    /// A frame the session does not know is skipped, and the next one carried out.
    @Test func frameOfAnUnknownKindIsSkipped() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send([WireFrame(.terminal, kind: 6, payload: [27, 91, 73]), controlFrame(#"{"type":"focus"}"#)])
        served.window.send(.show(bytes("next")))

        await waitUntil { served.window.frameCount == 3 }

        #expect(try served.window.events().last == .output(.appPrinted(bytes("next"))))
        #expect(!served.window.hasEnded)
    }

    // MARK: Versions

    /// A window that speaks only versions the session does not is told so, and
    /// nothing it asked for is carried out.
    @Test func windowOfAnotherVersionIsToldSoAndNothingIsCarriedOut() async throws {
        let served = serve()

        defer {
            served.window.close()
        }
        let newer = WireHello(version: 3, minVersion: 2, features: [], emulator: EmulatorIdentity.current)

        served.window.send(.hello(newer))
        served.window.send(.show(bytes("never shown")))

        await waitUntil { served.window.hasEnded }
        await served.serving.value

        #expect(try served.window.events() == [
            .hello(.current),
            .closed(.versionMismatch(session: .current, window: newer)),
        ])
    }

    /// A newer session still speaks the window's version, and serves it.
    @Test func windowOfAnOlderVersionTheSessionStillSpeaksIsServed() async throws {
        let newer = WireHello(version: 3, minVersion: 1, features: ["images"], emulator: EmulatorIdentity.current)
        let served = serve(hello: newer)

        defer {
            served.window.close()
        }

        served.window.send(.hello(.current))
        served.window.send(.show(bytes("shown")))

        await waitUntil { served.window.frameCount == 3 }

        #expect(try served.window.events() == [
            .hello(newer),
            .output(.processesChanged(nil)),
            .output(.appPrinted(bytes("shown"))),
        ])
    }

    // MARK: The end

    /// How a connection ends from the window's end.
    enum Ending: CaseIterable {
        /// The window lets go, as it does when its tab closes.
        case close

        /// The transport ends without a word, as when the app is gone.
        case endOfStream

        /// The transport ends in the middle of a frame.
        case endInsideAFrame
    }

    /// The server holds the session for as long as the session's outputs last, and
    /// nobody holds it once whoever runs the session let go of it: here, when the
    /// one window's connection ended.
    @Test(arguments: Ending.allCases)
    func sessionIsReleasedOnceItWasLetGoOfAfterItsConnectionEnded(ending: Ending) async {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()
        let window = WirePeer(windowEnd)
        weak var held: RelaySession?
        var serving: Task<Void, Never>?

        do {
            let session = RelaySession()

            held = session
            serving = SessionServer.servingOneWindow(of: session, over: sessionEnd)
        }

        window.send(.hello(.current))
        window.send(.show(bytes("served")))

        await waitUntil { window.frameCount == 3 }

        #expect(held != nil)

        switch ending {
        case .close:
            window.send(.close)

        case .endOfStream:
            window.close()

        case .endInsideAFrame:
            window.send(bytes: [1, 0, 0, 0, 0, 9, 0])
            window.close()
        }

        await serving?.value
        serving = nil

        await waitUntil { held == nil }

        #expect(held == nil)
        #expect(window.hasEnded)
    }

    /// The window lets go: the session's end closes its transport too, without a
    /// reason, because nothing went wrong.
    @Test func lettingGoEndsTheConnectionWithoutAReason() async throws {
        let served = serve()

        defer {
            served.window.close()
        }

        await greet(served)

        served.window.send(.close)

        await served.serving.value
        await waitUntil { served.window.hasEnded }

        #expect(served.window.hasEnded)
        #expect(try served.window.events() == [.hello(.current), .output(.processesChanged(nil))])
    }

    // MARK: The log

    /// In a process of its own nobody but the log hears how a connection went: who
    /// the window was, and which way the connection ended.
    @Test(arguments: zip(Ending.allCases, ["let go of the session", "connection to the window ended", "cut in the middle of a frame"]))
    func logSaysWhoTheWindowWasAndHowTheConnectionEnded(ending: Ending, words: String) async {
        let log = LogLines()
        let served = serve(log: log)

        served.window.send(.hello(.current))

        switch ending {
        case .close:
            served.window.send(.close)

        case .endOfStream:
            served.window.close()

        case .endInsideAFrame:
            served.window.send(bytes: [1, 0, 0, 0, 0, 9, 0])
            served.window.close()
        }

        await served.serving.value

        #expect(log.lines.count == 2)
        #expect(log.lines.first?.contains("version \(WireHello.current.version) is spoken") == true)
        #expect(log.lines.last?.contains(words) == true)

        // Only a window that went in the middle of writing is something that went
        // wrong: the rest merely happened.
        #expect(log.errors.count == (ending == .endInsideAFrame ? 1 : 0))
    }

    /// What cannot be read is in the log as it is in the reason the window gets.
    @Test func logSaysWhatCouldNotBeRead() async throws {
        let log = LogLines()
        let served = serve(log: log)

        defer {
            served.window.close()
        }

        served.window.send(.attach)

        await served.serving.value
        await waitUntil { served.window.hasEnded }

        #expect(log.errors == ["The window sent what cannot be read: \(WireError.helloExpected.message)"])
        #expect(log.lines == log.errors)
        #expect(try close(of: served.window) == WireClose(.helloExpected))
    }

    @Test func logSaysThatTheWindowSpeaksAnotherVersion() async {
        let log = LogLines()
        let served = serve(log: log)
        let newer = WireHello(version: 3, minVersion: 2, features: [], emulator: EmulatorIdentity.current)

        defer {
            served.window.close()
        }

        served.window.send(.hello(newer))

        await served.serving.value

        #expect(log.lines.count == 1)
        #expect(log.hasError("another version"))
    }

    /// The log carries reasons and numbers, and never what was typed or shown.
    @Test func logHoldsNothingOfWhatWasTypedOrShown() async {
        let log = LogLines()
        let served = serve(log: log)

        served.window.send(.hello(.current))
        served.window.send(.show(bytes("a secret shown")))
        served.window.send(.write(bytes("a secret typed")))
        served.window.send(.close)

        await served.serving.value

        #expect(!log.contains("secret"))
    }
}
