//
//  SessionServerWindowsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// A session that outlives its window: one server, and one window after another, each
/// over a pipe in memory with the test as the window. The test also plays the shell, by
/// putting into the session's inbox what a shell would print. No shell is started.
///
/// Every test lets go of its session when it is done, which ends the server's task.
///
/// The tests run one after the other, for the reason `SessionServerTests` gives.
@Suite(.serialized)
@MainActor
struct SessionServerWindowsTests {
    /// A session with its server, and what the test holds of both.
    private struct Hosted {
        let server: SessionServer
        let session: RelaySession
        let inbox: RelayInbox
        let shell: FakeShell
        let events: Collected<SessionServerEvent>
        let log: LogLines
    }

    /// A window's end of a connection, and the task that serves it.
    private struct Window {
        let peer: WirePeer
        let serving: Task<Void, Never>
    }

    /// - Parameter limit: How many bytes of output may wait unshown.
    private func host(limit: Int = 1 << 20, hello: WireHello = .current) -> Hosted {
        let inbox = RelayInbox(limit: limit)
        let shell = FakeShell()
        let session = RelaySession(inbox: inbox, shell: shell)
        let events = Collected<SessionServerEvent>()
        let log = LogLines()

        let server = SessionServer(session: session, hello: hello, log: log.log) { event in
            events.add(event)
        }

        Task {
            await server.run()
        }

        return Hosted(server: server, session: session, inbox: inbox, shell: shell, events: events, log: log)
    }

    /// Connects a window, which says nothing yet.
    private func connect(to hosted: Hosted) -> Window {
        let (windowEnd, sessionEnd) = MemoryPipeEnd.pair()

        let serving = Task {
            await hosted.server.serve(sessionEnd)
        }

        return Window(peer: WirePeer(windowEnd), serving: serving)
    }

    /// Connects a window that says `hello`, and waits for what a session answers it
    /// with: its own `hello`, and what the shell is to the system.
    private func greet(_ hosted: Hosted, hello: WireHello = .current) async -> Window {
        let window = connect(to: hosted)

        window.peer.send(.hello(hello))

        await waitUntil { window.peer.frameCount == 2 }

        return window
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

    // MARK: One window after another

    /// The first window goes without a word, and the session is still there for the
    /// next one, which is told what the shell is and served.
    @Test func secondWindowIsServedAfterTheFirstWent() async throws {
        let hosted = host()
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)

        defer {
            hosted.session.close()
        }

        hosted.shell.become(atPrompt)

        let first = await greet(hosted)

        first.peer.send(.show(bytes("\u{1B}]2;kept\u{07}")))

        await waitUntil { first.peer.frameCount == 4 }

        first.peer.close()

        await first.serving.value

        let second = await greet(hosted)

        second.peer.send(.attach)

        await waitUntil { second.peer.frameCount >= 3 && (try? second.peer.events().count) == 3 }

        let events = try second.peer.events()

        guard case .output(.painted(let paint)) = try #require(events.last) else {
            Issue.record("A paint was to come last, but \(events) did")
            return
        }

        #expect(events.prefix(2) == [.hello(.current), .output(.processesChanged(atPrompt))])
        #expect(paint.title == "kept")

        second.peer.close()

        await second.serving.value
    }

    /// A session serves one window. A second one that connects takes its place, and
    /// the first is told so with the last frame it gets.
    @Test func windowThatConnectsReplacesTheOneBeforeWhichIsToldSo() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let first = await greet(hosted)
        let second = await greet(hosted)

        await first.serving.value
        await waitUntil { first.peer.hasEnded }

        #expect(first.peer.hasEnded)
        #expect(try first.peer.events().last == .closed(.replacedByAnotherWindow))
        #expect(WireClose.replacedByAnotherWindow.reason == "replaced")
        #expect(hosted.log.contains("Another window connected"))

        // The second is the one that is served from here on.
        second.peer.send(.show(bytes("to the second")))

        await waitUntil { second.peer.frameCount == 3 }

        #expect(try second.peer.events().last == .output(.appPrinted(bytes("to the second"))))
        #expect(!second.peer.hasEnded)
        #expect(try first.peer.events().count == 3)

        second.peer.close()

        await second.serving.value
    }

    /// What was told right after the window's `hello`, also when nothing changed
    /// since a window was last told: this window was told nothing.
    @Test func windowThatConnectsIsToldWhatTheShellIsAlsoWhenThatDidNotChange() async throws {
        let hosted = host()
        let atPrompt = ShellProcesses(shell: 500, foreground: 500)

        defer {
            hosted.session.close()
        }

        hosted.shell.become(atPrompt)

        let first = await greet(hosted)

        first.peer.close()

        await first.serving.value

        let second = await greet(hosted)

        #expect(try first.peer.events() == [.hello(.current), .output(.processesChanged(atPrompt))])
        #expect(try second.peer.events() == [.hello(.current), .output(.processesChanged(atPrompt))])

        second.peer.close()

        await second.serving.value
    }

    /// A window of a version the session does not speak is told so, and the session
    /// stays as it is for a window that speaks its version.
    @Test func windowOfAnotherVersionLeavesTheSessionForTheNextWindow() async throws {
        let hosted = host()
        let newer = WireHello(version: 9, minVersion: 9, features: [], emulator: EmulatorIdentity.current)

        defer {
            hosted.session.close()
        }

        let stranger = connect(to: hosted)

        stranger.peer.send(.hello(newer))
        stranger.peer.send(.start(.sample))

        await stranger.serving.value
        await waitUntil { stranger.peer.hasEnded }

        #expect(try stranger.peer.events() == [.hello(.current), .closed(.versionMismatch(session: .current, window: newer))])
        #expect(hosted.shell.calls.isEmpty)
        #expect(hosted.events.all == [.windowGone])

        let window = await greet(hosted)

        window.peer.send(.show(bytes("served")))

        await waitUntil { window.peer.frameCount == 3 }

        #expect(try window.peer.events().last == .output(.appPrinted(bytes("served"))))

        window.peer.close()

        await window.serving.value
    }

    // MARK: Output and credit between windows

    /// With no window nobody gives back what the shell printed, so the server gives
    /// back all of it: a shell that prints into a session nobody looks at is not
    /// held back.
    @Test func wholeReadIsGivenBackWhileNoWindowIsConnected() async {
        let hosted = host(limit: 4)

        defer {
            hosted.session.close()
        }

        let first = print("abcdefgh", into: hosted.inbox)

        await waitUntil { first.isRaised }

        let second = print("ijklmnop", into: hosted.inbox)

        await waitUntil { second.isRaised }

        #expect(first.isRaised)
        #expect(second.isRaised)
    }

    /// The same for a window that connected and has not said who it is.
    @Test func wholeReadIsGivenBackWhileTheWindowHasNotSaidHello() async {
        let hosted = host(limit: 4)

        defer {
            hosted.session.close()
        }

        let window = connect(to: hosted)

        await waitUntil { window.peer.frameCount == 1 }

        let printed = print("abcdefgh", into: hosted.inbox)

        await waitUntil { printed.isRaised }

        #expect(printed.isRaised)
        #expect(window.peer.frameCount == 1)

        window.peer.close()

        await window.serving.value
    }

    /// A window goes with bytes it was sent and never gave back. The server gives
    /// them back for it, or the shell would be held back for good.
    @Test func whatAWindowDidNotGiveBackIsGivenBackWhenItsConnectionEnds() async {
        let hosted = host(limit: 4)

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)
        let held = print("abcd", into: hosted.inbox)

        await waitUntil { window.peer.frameCount == 3 }
        try? await Task.sleep(for: .milliseconds(100))

        #expect(!held.isRaised)

        window.peer.close()

        await window.serving.value
        await waitUntil { held.isRaised }

        #expect(held.isRaised)
    }

    /// A window that connects to a session that ran before has no terminal for the
    /// output until it was painted: it is told that the shell printed, with nothing
    /// to show, and gets the bytes from its paint on.
    @Test func secondWindowGetsNoBytesOfOutputBeforeItsPaint() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let first = await greet(hosted)

        hosted.inbox.shellPrinted(bytes("one"))

        await waitUntil { first.peer.frameCount == 3 }

        #expect(try first.peer.events().last == .output(.shellPrinted(bytes("one"), read: 3)))

        first.peer.close()

        await first.serving.value

        let second = await greet(hosted)

        hosted.inbox.shellPrinted(bytes("two"))

        await waitUntil { second.peer.frameCount == 3 }

        #expect(try second.peer.events().last == .output(.shellPrinted([], read: 0)))

        second.peer.send(.attach)

        await waitUntil { (try? second.peer.events().count) == 4 }

        hosted.inbox.shellPrinted(bytes("three"))

        await waitUntil { (try? second.peer.events().count) == 5 }

        let events = try second.peer.events()

        guard case .output(.painted(let paint)) = try #require(events.dropFirst(3).first) else {
            Issue.record("A paint was to come fourth, but \(events) did")
            return
        }

        #expect(HeadlessTerminal.painted(with: paint).screen.contains("onetwo"))
        #expect(events.last == .output(.shellPrinted(bytes("three"), read: 5)))

        second.peer.close()

        await second.serving.value
    }

    /// What the session tells of a window that went is not for the window that took
    /// its place, though it comes out after that one said `hello`: the second window
    /// is not told that it has no terminal. It gets the session's outputs from where
    /// the session took it in.
    @Test func newsOfTheWindowBeforeDoesNotReachTheWindowThatReplacedIt() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let first = await greet(hosted)

        // Asked by the first window, and painted for nobody: the second window
        // replaces it in the same turn.
        first.peer.send(.attach)

        let second = connect(to: hosted)

        second.peer.send(.hello(.current))
        second.peer.send(.show(bytes("to the second")))

        await waitUntil { second.peer.frameCount == 3 }

        #expect(try second.peer.events() == [
            .hello(.current),
            .output(.processesChanged(nil)),
            .output(.appPrinted(bytes("to the second"))),
        ])

        second.peer.close()

        await first.serving.value
        await second.serving.value
    }

    /// A connection that ends before its window said `hello` was no window to the
    /// session: the first window that does say it has the session from its start, and
    /// is shown what the shell prints without a paint.
    @Test func connectionThatNeverSaidHelloIsNoWindowToTheSession() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let visitor = connect(to: hosted)

        await waitUntil { visitor.peer.frameCount == 1 }

        visitor.peer.close()

        await visitor.serving.value

        let window = await greet(hosted)

        hosted.inbox.shellPrinted(bytes("shown"))

        await waitUntil { window.peer.frameCount == 3 }

        #expect(try window.peer.events().last == .output(.shellPrinted(bytes("shown"), read: 5)))
        #expect(hosted.events.all == [.windowGone, .windowConnected])

        window.peer.close()

        await window.serving.value
    }

    // MARK: One shell

    /// A session has one shell: a second request to start one, as a window that
    /// connected later might send, starts none.
    @Test func secondStartIsDropped() async {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)

        window.peer.send(.start(.sample))
        window.peer.send(.start(.sample))
        window.peer.send(.show(bytes("after")))

        await waitUntil { window.peer.frameCount == 3 }

        let starts = hosted.shell.calls.filter { call in
            if case .start = call { true } else { false }
        }

        #expect(starts.count == 1)
        #expect(hosted.log.contains("A second start was ignored"))
        #expect(hosted.events.all == [.windowConnected, .shellStarted])

        window.peer.close()

        await window.serving.value
    }

    // MARK: Ended from outside

    /// A connection that is ended from outside, as by a signal, is told why with the
    /// last frame it gets, and the reason has left once `drained` returns.
    @Test func connectionEndedFromOutsideIsToldWhyLast() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)

        await hosted.server.endConnection(.sessionTerminated)
        await hosted.server.drained()
        await window.serving.value
        await waitUntil { window.peer.hasEnded }

        #expect(window.peer.hasEnded)
        #expect(try window.peer.events().last == .closed(.sessionTerminated))
        #expect(WireClose.sessionTerminated.reason == "terminated")

        // With nobody connected, there is nobody to end.
        await hosted.server.endConnection(.sessionTerminated)
        await hosted.server.drained()

        #expect(hosted.events.all == [.windowConnected, .windowGone])
    }

    // MARK: What decides how long a session lives

    /// A window connected, the shell started and ended, the window went: each is
    /// told once, in the order it happened.
    @Test func serverTellsOfItsWindowAndItsShell() async {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)

        #expect(hosted.events.all == [.windowConnected])

        window.peer.send(.start(.sample))

        await waitUntil { hosted.events.all.count == 2 }

        hosted.inbox.put(.shellExited(code: 0))

        await waitUntil { hosted.events.all.count == 3 }

        window.peer.send(.close)

        await window.serving.value

        #expect(hosted.events.all == [.windowConnected, .shellStarted, .shellEnded, .windowGone])
    }

    /// A shell that could not be started is one that ended, to whoever asks how long
    /// the session lives, and it is told also while no window is connected.
    @Test func shellThatCouldNotBeStartedIsToldAsEndedAlsoWithoutAWindow() async {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        hosted.inbox.put(.shellFailedToStart("forkFailed(35)"))

        await waitUntil { !hosted.events.all.isEmpty }

        #expect(hosted.events.all == [.shellEnded])
    }

    /// What makes a descriptor runs in the server's actor, where the shell is
    /// started, and hands back what it made.
    @Test func closureRunsInTheServersActorAndHandsBackItsResult() async {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        #expect(await hosted.server.withoutForking { 6 * 7 } == 42)
    }
}
