//
//  SessionServerWatcherColorsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The colors a watcher tells a session (`WireFeature.watch`), as Zutto Agent tells
/// those of the Zutto on its Mac: taken while no window is there, and only when they
/// are other ones; ignored while a window is there, whose colors count. One server,
/// its window and watcher over pipes in memory, with the test as a shell the session
/// started by itself, as in `SessionServerWatchersTests`.
@Suite(.serialized)
@MainActor
struct SessionServerWatcherColorsTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    private struct Hosted {
        let server: SessionServer
        let session: RelaySession
        let inbox: RelayInbox
        let shell: FakeShell
    }

    /// A session whose shell runs, started by itself, and asked to be told of other
    /// colors (`CSI ? 2031 h`): the answer to the question after it is in once the
    /// request is.
    private func host() async -> Hosted {
        let inbox = RelayInbox()
        let shell = FakeShell(processes: ShellProcesses(shell: 500, foreground: 500))
        let session = RelaySession(inbox: inbox, shell: shell)
        let server = SessionServer(session: session, host: .sample)

        Task {
            await server.run()
        }

        await server.startShellOfItsOwn(.sample)

        let hosted = Hosted(server: server, session: session, inbox: inbox, shell: shell)

        print("\u{1B}[?2031h\u{1B}[?996n", into: hosted)

        await waitUntil { !written(to: hosted).isEmpty }

        return hosted
    }

    private func greet(_ hosted: Hosted, hello: WireHello) async -> WirePeer {
        let (peerEnd, sessionEnd) = MemoryPipeEnd.pair()
        let peer = WirePeer(peerEnd)

        Task {
            await hosted.server.serve(sessionEnd)
        }

        peer.send(.hello(hello))

        await waitUntil { peer.frameCount >= 2 }

        return peer
    }

    /// What the shell printed, on a thread, as a shell does.
    private func print(_ text: String, into hosted: Hosted) {
        let bytes = Array(text.utf8)

        Thread.detachNewThread {
            hosted.inbox.shellPrinted(bytes)
        }
    }

    /// Everything the session wrote to the shell, as text.
    private func written(to hosted: Hosted) -> String {
        hosted.shell.calls.reduce(into: "") { text, call in
            if case .write(let bytes) = call {
                text += String(decoding: bytes, as: UTF8.self)
            }
        }
    }

    /// What the session wrote to the shell after the first `count` characters.
    private func written(to hosted: Hosted, after count: Int) -> String {
        String(written(to: hosted).dropFirst(count))
    }

    /// While no window is there, a watcher's colors are taken: a program that asked
    /// is told of each change, and is answered with them; the same colors again are
    /// no change, and tell it nothing.
    @Test func watchersColorsAreTakenWhileNoWindowIsThere() async throws {
        let hosted = await host()

        defer {
            hosted.session.close()
        }

        let watcher = await greet(hosted, hello: .watcher)
        let before = written(to: hosted).count

        watcher.send(.restyle(.sample))
        await waitUntil { written(to: hosted, after: before).contains(Self.dark) }

        watcher.send(.restyle(.lightSample))
        await waitUntil { written(to: hosted, after: before).contains(Self.light) }

        // The same colors again, then a question: only its answer follows.
        watcher.send(.restyle(.lightSample))

        let told = written(to: hosted).count

        try await Task.sleep(for: .milliseconds(100))
        print("\u{1B}[?996n", into: hosted)
        await waitUntil { written(to: hosted).count > told }

        #expect(written(to: hosted, after: before) == Self.dark + Self.light + Self.light)
        #expect(!watcher.hasEnded)

        watcher.send(.close)
    }

    /// While a window is there, its colors count: a watcher's are ignored, and the
    /// watcher goes on.
    @Test func watchersColorsAreIgnoredWhileAWindowIsThere() async throws {
        let hosted = await host()

        defer {
            hosted.session.close()
        }

        let window = await greet(hosted, hello: .current)
        let watcher = await greet(hosted, hello: .watcher)

        let greeted = written(to: hosted).count

        // The window's colors are news to the program: no window's terminal shows
        // the tab, so the session tells it.
        window.send(.restyle(.sample))
        await waitUntil { written(to: hosted, after: greeted).contains(Self.dark) }

        let before = written(to: hosted).count

        watcher.send(.restyle(.lightSample))
        try await Task.sleep(for: .milliseconds(100))
        print("\u{1B}[?996n", into: hosted)
        await waitUntil { written(to: hosted).count > before }

        #expect(written(to: hosted, after: before) == Self.dark)
        #expect(!watcher.hasEnded)
        #expect(!window.hasEnded)

        window.send(.close)
        watcher.send(.close)
    }
}
