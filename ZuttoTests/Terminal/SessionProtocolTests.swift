//
//  SessionProtocolTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The whole way a tab on the relay takes: the window's client, a pipe in memory, the
/// session's server, and the real session side with its inbox, its relay and its
/// headless terminal. The test is the window, and plays the shell by putting into the
/// inbox what a shell would print. No shell is started.
///
/// Every case runs over a pipe that hands on what it is given, over pipes that cut
/// everything into pieces of one and of seven bytes, over two real pipes, and over two
/// connected sockets, with the transport a session in a process of its own is reached
/// through (`Wiring`).
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@Suite(.serialized)
@MainActor
struct SessionProtocolTests {
    /// A client and the session it speaks to, with the session's inbox and the
    /// shell that starts nothing.
    private struct Connected {
        let client: SessionClient
        let inbox: RelayInbox
        let shell: FakeShell
    }

    /// - Parameters:
    ///   - wiring: How the bytes travel between the two.
    ///   - limit: How many bytes of output may wait unshown.
    private func connect(_ wiring: Wiring, limit: Int = 1 << 20) async -> Connected {
        let (windowTransport, sessionTransport) = wiring.transports()
        let inbox = RelayInbox(limit: limit)
        let shell = FakeShell()
        let events = Collected<SessionServerEvent>()

        SessionServer.servingOneWindow(
            of: RelaySession(inbox: inbox, shell: shell),
            over: sessionTransport,
            events: events
        )

        let client = SessionClient(transport: windowTransport)

        // A session hands a window what it has once that window said hello. A real
        // shell prints only after a window had it started. The shell a test plays
        // waits for the window here.
        await waitUntil { events.all.contains(.windowConnected) }

        return Connected(client: client, inbox: inbox, shell: shell)
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// The first outputs of a client, as many as asked for.
    private func outputs(_ count: Int, of client: SessionClient) async -> [RelayOutput] {
        var seen: [RelayOutput] = []

        for await output in client.outputs {
            seen.append(output)

            if seen.count == count {
                break
            }
        }

        return seen
    }

    // MARK: What the session side does, through the protocol

    @Test(arguments: Wiring.all)
    func shellThatWasNeverStartedDoesNotRun(wiring: Wiring) async {
        let client = await connect(wiring).client

        #expect(!client.isRunning)
        #expect(client.processes == nil)
    }

    @Test(arguments: Wiring.all)
    func whatTheAppShowsAndDropsComesOutInTheOrderItWasTold(wiring: Wiring) async {
        let client = await connect(wiring).client

        client.resize(to: .sample)
        client.show([104, 105])
        client.show(bytes("\u{1B}]7501;state=working:app=test\u{07}"))
        client.clearProgramStatus()
        client.show([33])

        #expect(await outputs(5, of: client) == [
            .appPrinted([104, 105]),
            .appPrinted(bytes("\u{1B}]7501;state=working:app=test\u{07}")),
            .programStatusChanged([RelayProgramStatus(id: "", state: .working, app: "test")]),
            .programStatusChanged([]),
            .appPrinted([33]),
        ])
    }

    @Test(arguments: Wiring.all)
    func fiftyThingsTheAppShowsComeOutInOrder(wiring: Wiring) async {
        let client = await connect(wiring).client

        for number in 1...50 {
            client.show(bytes("\u{1B}]2;title \(number)\u{07}"))
        }

        let seen = await outputs(100, of: client)

        #expect(seen == (1...50).flatMap { number -> [RelayOutput] in
            [.appPrinted(bytes("\u{1B}]2;title \(number)\u{07}")), .titleChanged("title \(number)")]
        })
    }

    /// The window's terminal goes and another comes: the session says from where
    /// there was none, and the paint for the next one holds what the tab holds by
    /// then, and has travelled whole.
    @Test(arguments: Wiring.all)
    func detachingAndAttachingComeOutInTheOrderTheyWereTold(wiring: Wiring) async throws {
        let client = await connect(wiring).client

        client.resize(to: .sample)
        client.restyle(.sample)
        client.show(bytes("before"))
        client.detach()
        client.show(bytes(" hidden"))
        client.attach()
        client.show(bytes(" after"))

        let seen = await outputs(5, of: client)

        guard case .painted(let paint) = try #require(seen.dropFirst(3).first) else {
            Issue.record("A paint was to come out fourth, but \(seen) did")
            return
        }

        let fresh = ViewlessTerminal.painted(with: paint, styledWith: .sample)

        #expect(seen.prefix(3) == [.appPrinted(bytes("before")), .detached, .appPrinted(bytes(" hidden"))])
        #expect(seen.last == .appPrinted(bytes(" after")))
        #expect(paint.size == (120, 40))
        #expect(fresh.screen.contains("before hidden"))
        #expect(!fresh.screen.contains("after"))

        // The paint brought the fingerprint of the headless terminal, and the
        // terminal that read the paint has the same.
        #expect(fresh.fingerprint == paint.fingerprint)
    }

    @Test(arguments: Wiring.all)
    func attachDetachAttachEndsWithTwoPaintsAroundThePlaceWithoutATerminal(wiring: Wiring) async {
        let client = await connect(wiring).client

        client.attach()
        client.detach()
        client.attach()

        let seen = await outputs(3, of: client)

        let kinds = seen.map { output -> String in
            switch output {
            case .painted: "painted"
            case .detached: "detached"
            default: "other"
            }
        }

        #expect(kinds == ["painted", "detached", "painted"])
    }

    @Test(arguments: Wiring.all)
    func closingEndsTheOutputs(wiring: Wiring) async {
        let client = await connect(wiring).client

        client.close()

        #expect(await outputs(1, of: client).isEmpty)
    }

    /// What a tab asks of its shell goes the whole way: the size first, then the
    /// start on a pty of that size, what is typed, and the end. The shell that
    /// starts is told as running, though it prints nothing.
    @Test(arguments: Wiring.all)
    func startTypingAndTheEndReachTheShell(wiring: Wiring) async {
        let connected = await connect(wiring)
        let client = connected.client
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)

        connected.shell.become(atPrompt)

        client.resize(to: .sample)
        client.start(executable: "/bin/zsh", environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"], name: "-zsh", directory: "/Users/me")
        client.write(bytes("ls\r")[...])

        await waitUntil { client.isRunning }

        #expect(client.processes == atPrompt)

        client.giveBack(2)
        client.terminate()
        client.show([33])

        #expect(await outputs(1, of: client) == [.appPrinted([33])])
        #expect(connected.shell.calls == [
            .resize(.sample),
            .start(executable: "/bin/zsh", environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"], name: "-zsh", directory: "/Users/me"),
            .write(bytes("ls\r")),
            .end,
        ])
    }

    /// A paste of more than a megabyte travels in several frames, and reaches the
    /// shell whole and in order.
    @Test(arguments: [Wiring.whole, .pieces(7), .descriptors, .socket])
    func pasteAboveAMegabyteReachesTheShellWhole(wiring: Wiring) async {
        let connected = await connect(wiring)
        let paste = (0..<(WireFrame.dataLimit + 5000)).map { UInt8(truncatingIfNeeded: $0 % 251) }

        connected.client.write(paste[...])

        await waitUntil(timeout: .seconds(20)) { connected.shell.calls.count == 2 }

        let written = connected.shell.calls.flatMap { call -> [UInt8] in
            if case .write(let bytes) = call { bytes } else { [] }
        }

        #expect(written == paste)
    }

    // MARK: The shell, played through the inbox

    /// What the shell prints reaches the window without the question that was
    /// answered, its end comes after everything it printed, and by then the window
    /// knows that it does not run.
    @Test(arguments: Wiring.all)
    func outputOfTheShellAndItsEndArriveInOrder(wiring: Wiring) async {
        let connected = await connect(wiring)
        let client = connected.client

        connected.shell.become(ShellProcesses(shell: 500, foreground: 500))
        connected.inbox.put(.shellStarted)

        await waitUntil { client.isRunning }

        #expect(client.processes == ShellProcesses(shell: 500, foreground: 500))

        connected.inbox.shellPrinted(bytes("a\u{1B}[5nb"))
        connected.shell.become(nil)
        connected.inbox.put(.shellExited(code: 3))

        let seen = await outputs(2, of: client)

        #expect(seen == [.shellPrinted(bytes("a\u{1B}\\b"), read: 4), .shellExited(code: 3)])
        #expect(!client.isRunning)
        #expect(client.processes == nil)
    }

    @Test(arguments: Wiring.all)
    func shellThatCouldNotBeStartedArrivesWithTheReason(wiring: Wiring) async {
        let connected = await connect(wiring)

        connected.inbox.put(.shellFailedToStart("forkFailed(35)"))

        #expect(await outputs(1, of: connected.client) == [.shellFailedToStart("forkFailed(35)")])
        #expect(!connected.client.isRunning)
    }

    /// A program takes the terminal's foreground and gives it back: the client knows
    /// each time, by the output that came with it.
    @Test(arguments: Wiring.all)
    func programInTheForegroundIsKnownWithTheOutputItWasNoticedWith(wiring: Wiring) async {
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)
        let inProgram = ShellProcesses(shell: 500, foreground: 612)
        let connected = await connect(wiring)
        let client = connected.client
        var printed = 0

        connected.shell.become(atPrompt)

        let reading = Task {
            for await output in client.outputs {
                if case .shellPrinted = output {
                    printed += 1
                }
            }
        }

        connected.inbox.shellPrinted(bytes("prompt"))

        await waitUntil { printed == 1 }

        #expect(client.processes == atPrompt)

        connected.shell.become(inProgram)
        connected.inbox.shellPrinted(bytes("program"))

        await waitUntil { printed == 2 }

        #expect(client.processes == inProgram)
        #expect(client.processes?.isShellInForeground == false)

        connected.shell.become(atPrompt)
        connected.inbox.shellPrinted(bytes("prompt"))

        await waitUntil { printed == 3 }

        #expect(client.processes?.isShellInForeground == true)

        client.close()
        await reading.value
    }

    // MARK: Credit, end to end

    /// A thread prints 300 lines, each with a question, into an inbox that lets 64
    /// bytes wait. The window gives back what it is handed, as `RelayedShell` does,
    /// and gets every line, in order, with `ST` where a question was: nothing waits
    /// for good, though the window is handed fewer bytes than the shell printed.
    @Test(arguments: Wiring.all)
    func shellThatPrintsFasterThanItIsShownIsHeldBackAndLosesNothing(wiring: Wiring) async {
        let lines = 300
        let connected = await connect(wiring, limit: 64)
        let client = connected.client
        let inbox = connected.inbox

        Thread.detachNewThread {
            for line in 1...lines {
                inbox.shellPrinted(Array("line \(line)\r\n\u{1B}[5n".utf8))
            }

            inbox.put(.shellExited(code: 0))
        }

        var window: [UInt8] = []
        var ended = false

        let reading = Task {
            for await output in client.outputs {
                switch output {
                case .shellPrinted(let bytes, let read):
                    window += bytes
                    client.giveBack(read)

                case .shellExited:
                    ended = true

                default:
                    break
                }
            }
        }

        await waitUntil(timeout: .seconds(30)) { ended }

        client.close()
        await reading.value

        #expect(ended)
        #expect(String(decoding: window, as: UTF8.self) == (1...lines).map { "line \($0)\r\n\u{1B}\\" }.joined())
    }

    /// One read of a megabyte and a half is more than a frame holds and more than may
    /// wait unshown. It arrives in pieces, whole and in order, and the shell goes on
    /// printing once the window has given the pieces back.
    @Test(arguments: [Wiring.whole, .descriptors, .socket])
    func outputAboveAMegabyteArrivesWholeAndTheShellGoesOn(wiring: Wiring) async {
        let connected = await connect(wiring)
        let client = connected.client
        let inbox = connected.inbox
        let line = Array("0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz\r\n".utf8)
        let printed = Array(repeating: line, count: (WireFrame.dataLimit * 3 / 2) / line.count).flatMap(\.self)
        let wentOn = Flag()

        Thread.detachNewThread {
            inbox.shellPrinted(printed)
            wentOn.raise()
            inbox.shellPrinted(Array("end".utf8))
        }

        var window: [UInt8] = []
        var pieces = 0

        let reading = Task {
            for await output in client.outputs {
                if case .shellPrinted(let bytes, let read) = output {
                    window += bytes
                    pieces += 1
                    client.giveBack(read)
                }
            }
        }

        await waitUntil(timeout: .seconds(30)) { window.count == printed.count + 3 }

        client.close()
        await reading.value

        #expect(printed.count > WireFrame.dataLimit)
        #expect(pieces == 3)
        #expect(wentOn.isRaised)
        #expect(window == printed + Array("end".utf8))
    }

    // MARK: The end

    /// A client that closes ends the server, which lets go of the session, and so
    /// does a client that is dropped without closing. Over real pipes that is also
    /// what closes the descriptors of both ends.
    @Test(arguments: [true, false], [Wiring.whole, .descriptors, .socket])
    func clientThatClosesOrIsDroppedReleasesTheSession(closes: Bool, wiring: Wiring) async throws {
        let (windowEnd, sessionEnd) = wiring.transports()
        weak var held: RelaySession?
        var client: SessionClient?

        do {
            let session = RelaySession()

            held = session

            SessionServer.servingOneWindow(of: session, over: sessionEnd)

            client = SessionClient(transport: windowEnd)
        }

        client?.show([33])

        #expect(await outputs(1, of: try #require(client)) == [.appPrinted([33])])
        #expect(held != nil)

        if closes {
            client?.close()
        }

        client = nil

        await waitUntil { held == nil }

        #expect(held == nil)
    }
}
