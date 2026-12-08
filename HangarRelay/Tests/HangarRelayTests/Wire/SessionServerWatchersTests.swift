//
//  SessionServerWatchersTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Watchers of a session (`WireFeature.watch`), and the line a session types into a
/// shell it started by itself: one server, its window and watchers over pipes in
/// memory, with the test as the shell, as in `SessionServerWindowsTests`.
@Suite(.serialized)
@MainActor
struct SessionServerWatchersTests {
    private struct Hosted {
        let server: SessionServer
        let session: RelaySession
        let inbox: RelayInbox
        let shell: FakeShell
        let events: Collected<SessionServerEvent>
    }

    private struct Peer {
        let peer: WirePeer
        let serving: Task<Void, Never>
    }

    private let report = "\u{1B}]7501;state=working:app=test\u{07}"
    private let working = RelayProgramStatus(id: "", state: .working, app: "test")

    private func host() -> Hosted {
        let inbox = RelayInbox()
        let shell = FakeShell()
        let session = RelaySession(inbox: inbox, shell: shell)
        let events = Collected<SessionServerEvent>()

        let server = SessionServer(session: session, host: .sample) { event in
            events.add(event)
        }

        Task {
            await server.run()
        }

        return Hosted(server: server, session: session, inbox: inbox, shell: shell, events: events)
    }

    private func connect(to hosted: Hosted) -> Peer {
        let (peerEnd, sessionEnd) = MemoryPipeEnd.pair()

        let serving = Task {
            await hosted.server.serve(sessionEnd)
        }

        return Peer(peer: WirePeer(peerEnd), serving: serving)
    }

    private func greet(_ hosted: Hosted, hello: WireHello = .current) async -> Peer {
        let peer = connect(to: hosted)

        peer.peer.send(.hello(hello))

        await waitUntil { peer.peer.frameCount == 2 }

        return peer
    }

    /// What the shell printed, on a thread, as a shell does.
    private func print(_ text: String, into inbox: RelayInbox) {
        let bytes = Array(text.utf8)

        Thread.detachNewThread {
            inbox.shellPrinted(bytes)
        }
    }

    private func events(of peer: Peer, count: Int) async throws -> [SessionEvent] {
        await waitUntil { ((try? peer.peer.events().count) ?? 0) >= count }

        return try peer.peer.events()
    }

    /// A watcher replaces no window: the window goes on, and the watcher is told
    /// what the program reports, the title and the shell's end, nothing else.
    @Test func watcherReplacesNoWindowAndHearsTheStatusTitleAndEnd() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted)
        let watcher = await greet(hosted, hello: .watcher)

        print("text\u{1B}]0;build\u{07}" + report, into: hosted.inbox)

        _ = try await events(of: watcher, count: 4)

        hosted.inbox.put(.shellExited(code: 0))

        let heard = try await events(of: watcher, count: 5)

        #expect(
            Array(heard.prefix(5)) == [
                .hello(.session),
                .output(.programStatusChanged([])),
                .output(.titleChanged("build")),
                .output(.programStatusChanged([working])),
                .output(.shellExited(code: 0)),
            ]
        )

        #expect(!window.peer.hasEnded)
        #expect(try !window.peer.events().contains(.closed(.replacedByAnotherWindow)))
        #expect(hosted.events.all == [.windowConnected, .shellEnded])

        window.peer.send(.close)
        watcher.peer.send(.close)

        await window.serving.value
        await watcher.serving.value
    }

    /// A watcher that comes later is told what is so now, first.
    @Test func watcherIsToldWhatIsSoWhenItComes() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        print(report + "\u{1B}]0;vim\u{07}", into: hosted.inbox)

        for _ in 0..<500 where await hosted.server.title != "vim" {
            try await Task.sleep(for: .milliseconds(10))
        }

        let watcher = connect(to: hosted)

        watcher.peer.send(.hello(.watcher))

        let heard = try await events(of: watcher, count: 3)

        #expect(heard == [.hello(.session), .output(.programStatusChanged([working])), .output(.titleChanged("vim"))])
        #expect(hosted.events.all.isEmpty)

        watcher.peer.close()

        await watcher.serving.value
    }

    /// A window replaces the one before when it says `hello`, not when it connects.
    @Test func windowReplacesTheOneBeforeAtItsHello() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        let first = await greet(hosted)
        let second = connect(to: hosted)

        await waitUntil { second.peer.frameCount == 1 }

        #expect(!first.peer.hasEnded)

        second.peer.send(.hello(.current))

        await first.serving.value

        #expect(try first.peer.events().last == .closed(.replacedByAnotherWindow))

        second.peer.close()

        await second.serving.value
    }

    /// The line a session is handed is typed once the shell went quiet after
    /// printing its prompt, once.
    @Test func lineIsTypedOnceTheShellShowedItsPrompt() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample, typing: "claude --resume 5d6e")

        print("me@mac ~ % ", into: hosted.inbox)

        let typed = FakeShell.Call.write(Array("claude --resume 5d6e\r".utf8))

        await waitUntil { hosted.shell.calls.contains(typed) }

        print("more", into: hosted.inbox)

        try await Task.sleep(for: .milliseconds(600))

        #expect(hosted.shell.calls.count { $0 == typed } == 1)
    }

    /// A shell that ended is typed nothing.
    @Test func shellThatEndedIsTypedNothing() async throws {
        let hosted = host()

        defer {
            hosted.session.close()
        }

        await hosted.server.startShellOfItsOwn(.sample, typing: "claude")

        print("bye", into: hosted.inbox)
        hosted.inbox.put(.shellExited(code: 0))

        try await Task.sleep(for: .milliseconds(600))

        #expect(!hosted.shell.calls.contains { if case .write = $0 { true } else { false } })
    }
}
