//
//  SessionServerColorsHost.swift
//  ZuttoTests
//

import Foundation
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// One server whose session started its shell by itself, with the test as that shell,
/// for the tests of the colors a watcher and a window tell: the shell asked to be told
/// of other colors (`CSI ? 2031 h`), and what the session writes to it is read as text.
@MainActor
struct SessionServerColorsHost {
    static let light = "\u{1B}[?997;2n"
    static let dark = "\u{1B}[?997;1n"

    let server: SessionServer
    let session: RelaySession
    let inbox: RelayInbox
    let shell: FakeShell

    /// A session whose shell runs and asked to be told: the answer to the question
    /// after the request is in once the request is.
    static func started() async -> SessionServerColorsHost {
        let inbox = RelayInbox()
        let shell = FakeShell(processes: ShellProcesses(shell: 500, foreground: 500))
        let session = RelaySession(inbox: inbox, shell: shell)
        let server = SessionServer(session: session, host: .sample)

        Task {
            await server.run()
        }

        await server.startShellOfItsOwn(.sample)

        let hosted = SessionServerColorsHost(server: server, session: session, inbox: inbox, shell: shell)

        hosted.print("\u{1B}[?2031h\u{1B}[?996n")
        await waitUntil { !hosted.written.isEmpty }

        return hosted
    }

    /// A connection that said `hello`, and was answered.
    func greet(_ hello: WireHello) async -> WirePeer {
        let (peerEnd, sessionEnd) = MemoryPipeEnd.pair()
        let peer = WirePeer(peerEnd)

        Task {
            await server.serve(sessionEnd)
        }

        peer.send(.hello(hello))

        await waitUntil { peer.frameCount >= 2 }

        return peer
    }

    /// Lets go of a connection, and waits until the session ended it: whatever it
    /// sent before was carried out.
    func letGo(of peer: WirePeer) async {
        peer.send(.close)

        await waitUntil { peer.hasEnded }
    }

    /// What the shell printed, on a thread, as a shell does.
    func print(_ text: String) {
        let bytes = Array(text.utf8)

        Thread.detachNewThread {
            inbox.shellPrinted(bytes)
        }
    }

    /// Asks the session whether it is light or dark, and returns what it wrote to the
    /// shell from `count` characters on, once the answer is in.
    func ask(after count: Int) async -> String {
        let before = written.count

        print("\u{1B}[?996n")
        await waitUntil { written.count > before }

        return written(after: count)
    }

    /// Everything the session wrote to the shell, as text.
    var written: String {
        shell.calls.reduce(into: "") { text, call in
            if case .write(let bytes) = call {
                text += String(decoding: bytes, as: UTF8.self)
            }
        }
    }

    /// What the session wrote to the shell after the first `count` characters.
    func written(after count: Int) -> String {
        String(written.dropFirst(count))
    }
}
