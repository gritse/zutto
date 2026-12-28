//
//  SessionToolTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The real `zutto-session`, built beside the app the tests run in: `start` leaves a session
/// that is nobody's child, the test connects to its socket as one window after
/// another, and `connect` carries the protocol over its standard input and output.
///
/// A session outlives the test that started it, so every test runs inside
/// `SessionSandbox.run`, which ends what the test started and removes its sockets.
///
/// No shell is started. Where a test needs a program on a pty, it is `/bin/pwd`, which
/// ends at once, or `/bin/cat`, which stays: a session without a shell that runs ends
/// with its window, so a test of what outlives a window needs a program that stays.
///
/// The tests run one after the other: each starts processes.
@Suite(.serialized)
@MainActor
struct SessionToolTests {
    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// A window's connection to a session, as a tab's client has it, and the
    /// transport under it, which a test closes to go without a word.
    private struct Window {
        let client: SessionClient
        let transport: DescriptorTransport
        let seen: SeenOutputs
    }

    private func connectWindow(on socket: String, in sandbox: SessionSandbox, hello: WireHello = .current) throws -> Window {
        let transport = try sandbox.transport(to: socket)
        let client = SessionClient(transport: transport, hello: hello)

        return Window(client: client, transport: transport, seen: SeenOutputs(client))
    }

    /// Has the session run `/bin/cat` where a shell would be, and waits until the
    /// window knows its process.
    private func startCat(through window: Window, in sandbox: SessionSandbox) async throws -> pid_t {
        window.client.resize(to: .sample)
        window.client.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

        await waitUntil(timeout: .seconds(20)) { (window.client.processes?.shell ?? 0) > 0 }

        let shell = try #require(window.client.processes?.shell)

        sandbox.note(shell: shell, running: "cat")

        return shell
    }

    private func isGone(_ pid: pid_t) async -> Bool {
        await waitUntil(timeout: .seconds(20)) { !SessionSandbox.isAlive(pid) }

        return !SessionSandbox.isAlive(pid)
    }

    // MARK: Starting

    /// `start` returns once the session listens, and prints its process: a session
    /// of its own that is nobody's child, behind a socket in a folder of the
    /// person's alone. A window that goes from a session without a shell ends it,
    /// and the socket goes with it.
    @Test func startLeavesASessionThatIsNobodysChildAndListens() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()

            #expect(SessionSandbox.isAlive(started.pid))
            #expect(getsid(started.pid) == started.pid)
            // Nobody's child here: whoever started it is gone, and what adopted it
            // is the first process, or one nearer that said it would.
            #expect(SessionSandbox.parent(of: started.pid) != nil)
            #expect(SessionSandbox.parent(of: started.pid) != getpid())
            #expect(SocketByHand.mode(of: SessionSandbox.folder) == S_IFDIR | 0o700)
            #expect(SocketByHand.mode(of: started.socket).map { $0 & 0o777 } == 0o600)

            let descriptor = try sandbox.connect(to: started.socket)

            #expect(SessionSocket.peer(of: descriptor) == SessionPeer(pid: started.pid, uid: getuid()))

            // The session has taken the connection once its hello is here. One that
            // is closed before it was accepted never was one to the session.
            await waitUntil(timeout: .seconds(20)) { DescriptorPipes.bytesWaiting(on: descriptor) > 0 }

            close(descriptor)

            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
        }
    }

    /// A path that does not fit an address is said so, with its length, and nothing
    /// is started.
    @Test func startWithAPathThatIsTooLongSaysSo() async throws {
        try await SessionSandbox.run { sandbox in
            let path = SocketByHand.path(of: SessionSocket.maxPathLength + 1, in: SessionSandbox.folder)
            let run = try await sandbox.runTool(["start", path])

            #expect(run.status == EX_USAGE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == "zutto-session: the socket's path is 104 bytes long, and at most 103 fit\n")
        }
    }

    /// A socket a session listens on is left to that session.
    @Test func startOnASocketASessionListensOnSaysSoWithAStatusOfItsOwn() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let run = try await sandbox.runTool(["start", started.socket])

            #expect(run.status == SessionExitStatus.listensAlready)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == "zutto-session: a session listens there already\n")
        }
    }

    /// What the tool says of itself when it is asked something else: also `stdio`,
    /// which served a window over the tool's own standard input and output before
    /// sessions outlived the app.
    @Test func anythingElseIsAnsweredWithTheUsage() async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runTool(["stdio"])

            #expect(run.status == EX_USAGE)
            #expect(String(decoding: run.errors, as: UTF8.self) == SessionCommand.usage)
        }
    }

    // MARK: Serving

    /// What the window shows goes to the session, through its headless terminal, and
    /// what that terminal learned comes back: the two speak the protocol over the
    /// socket. A window that lets go of a session without a shell ends it.
    @Test func sessionAnswersThroughTheProtocolAndEndsWithAWindowThatLetsGo() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)

            window.client.resize(to: .sample)
            window.client.show(bytes("\u{1B}]2;from the session\u{07}"))

            await waitUntil(timeout: .seconds(20)) { window.seen.outputs.count == 2 }

            #expect(window.seen.outputs == [
                .appPrinted(bytes("\u{1B}]2;from the session\u{07}")),
                .titleChanged("from the session"),
            ])
            #expect(window.client.loss == nil)

            window.client.close()

            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
            #expect(window.client.loss == nil)
        }
    }

    /// The session starts what it is told to on a pty, where it is told to, and says
    /// what it printed and how it ended. `/bin/pwd` stands for the shell: it prints
    /// where it is and exits.
    @Test func sessionStartsAProgramOnAPtyWhereItIsTold() async throws {
        try await SessionSandbox.run { sandbox in
            let folder = try TemporaryFolder()
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)

            window.client.resize(to: .sample)
            window.client.start(executable: "/bin/pwd", environment: ["LANG=en_US.UTF-8"], name: "pwd", directory: folder.url.path)

            await waitUntil(timeout: .seconds(30)) { window.seen.outputs.contains(.shellExited(code: 0)) }

            #expect(window.seen.outputs.last == .shellExited(code: 0))
            #expect(window.seen.printed.contains(folder.url.lastPathComponent), "pwd printed \(window.seen.printed.debugDescription)")
            #expect(window.seen.printed.hasSuffix("\r\n"))

            // The shell ended with its window there: the session serves on until
            // that window goes.
            #expect(SessionSandbox.isAlive(started.pid))

            window.client.close()

            #expect(await isGone(started.pid))
        }
    }

    // MARK: A session outlives its window

    /// The window goes without a word, as an app that quits or crashes does, and the
    /// program in the session runs on. The next window is told which process that
    /// is, is painted, and types into the same program. Ending the shell and letting
    /// go then leaves no process and no socket.
    @Test func sessionOutlivesItsWindowAndTheNextWindowFindsItsShell() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let first = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: first, in: sandbox)

            first.client.write(bytes("typed before\r")[...])

            await waitUntil(timeout: .seconds(20)) { first.seen.printed.contains("typed before") }

            first.transport.close()

            await waitUntil { first.seen.hasEnded }

            let second = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { second.client.processes?.shell == shell }

            #expect(second.client.processes?.shell == shell)
            #expect(SessionSandbox.isAlive(shell))
            #expect(SessionSandbox.isAlive(started.pid))

            second.client.resize(to: .sample)
            second.client.attach()

            await waitUntil(timeout: .seconds(20)) { !second.seen.outputs.isEmpty }

            guard case .painted(let paint) = try #require(second.seen.outputs.first) else {
                Issue.record("A paint was to come first, but \(second.seen.outputs) did")
                return
            }

            #expect(ViewlessTerminal.painted(with: paint).screen.contains("typed before"))

            second.client.write(bytes("x")[...])

            await waitUntil(timeout: .seconds(20)) { second.seen.printed.contains("x") }

            #expect(second.seen.printed == "x")

            second.client.terminate()
            second.client.close()

            #expect(await isGone(shell))
            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
        }
    }

    /// A second window takes the session from the first, which is told so.
    @Test func secondWindowTakesTheSessionFromTheFirst() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let first = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: first, in: sandbox)
            let second = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { first.seen.hasEnded && second.client.processes?.shell == shell }

            #expect(first.seen.hasEnded)
            #expect(first.client.loss == .replaced)
            #expect(second.client.processes?.shell == shell)
            #expect(second.client.loss == nil)

            second.client.terminate()
            second.client.close()

            #expect(await isGone(started.pid))
        }
    }

    /// The program in a session ends while no window is connected: the session is
    /// done, and nothing listens for the next window.
    @Test func sessionWhoseShellEndsWithoutAWindowIsGone() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: window, in: sandbox)

            window.transport.close()

            await waitUntil { window.seen.hasEnded }

            kill(shell, SIGKILL)

            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
            #expect(throws: SessionSocketError.noSession(errno: ENOENT)) {
                _ = try SessionSocket.connect(to: started.socket)
            }
        }
    }

    /// A window of a version the session does not speak is told so, and the session
    /// stays for a window that speaks its version.
    @Test func windowOfAnotherVersionIsToldSoAndTheNextWindowIsServed() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let first = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: first, in: sandbox)

            first.transport.close()

            await waitUntil { first.seen.hasEnded }

            let newer = WireHello(version: 9, minVersion: 9, features: [], emulator: EmulatorIdentity.current)
            let strangersTransport = try sandbox.transport(to: started.socket)
            let stranger = WirePeer(strangersTransport)

            stranger.send(.hello(newer))

            await waitUntil(timeout: .seconds(20)) { stranger.hasEnded }

            #expect(try stranger.events() == [.hello(.session), .closed(.versionMismatch(session: .session, window: newer))])

            strangersTransport.close()

            // The same through a tab's client: the session is lost to it as one of
            // an older version than the window's.
            let unfit = try connectWindow(on: started.socket, in: sandbox, hello: newer)

            await waitUntil(timeout: .seconds(20)) { unfit.seen.hasEnded }

            #expect(unfit.client.loss == .olderVersion)

            let second = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { second.client.processes?.shell == shell }

            #expect(second.client.processes?.shell == shell)

            second.client.terminate()
            second.client.close()

            #expect(await isGone(started.pid))
        }
    }

    // MARK: A session that is ended, and one that is killed

    /// SIGTERM means "end the session": its window loses it, its shell ends, and
    /// its socket is removed.
    @Test func sigtermEndsTheSessionItsShellAndItsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: window, in: sandbox)

            kill(started.pid, SIGTERM)

            await waitUntil(timeout: .seconds(20)) { window.seen.hasEnded }

            #expect(window.client.loss == .sessionEnded)
            #expect(await isGone(shell))
            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))

            window.client.close()
        }
    }

    /// The session is killed, as by a crash: its window loses it, and what the tab
    /// still asks of it neither does anything nor ends the app with SIGPIPE. Its
    /// socket's file stays behind, with nobody listening.
    @Test func sessionThatIsKilledIsALossAndWritingToItEndsNothing() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)

            window.client.show(bytes("\u{1B}]2;alive\u{07}"))

            await waitUntil(timeout: .seconds(20)) { window.seen.outputs.count == 2 }

            kill(started.pid, SIGKILL)

            await waitUntil(timeout: .seconds(20)) { window.seen.hasEnded }

            #expect(window.seen.hasEnded)
            #expect(window.client.loss == .sessionEnded)
            #expect(!window.client.isRunning)

            for _ in 0..<50 {
                window.client.write(bytes("typed into nothing")[...])
            }

            await waitUntil { !SessionSandbox.isAlive(started.pid) }

            window.client.terminate()

            #expect(window.client.loss == .sessionEnded)
            #expect(SocketByHand.isSocket(at: started.socket))
            #expect(throws: SessionSocketError.noSession(errno: ECONNREFUSED)) {
                _ = try SessionSocket.connect(to: started.socket)
            }

            window.client.close()
        }
    }

    /// The socket's file is deleted under a session, and SIGUSR1 has it made again:
    /// the window that is connected stays, and the next one finds the session.
    @Test func socketThatWasDeletedIsMadeAgainAtSIGUSR1() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: window, in: sandbox)

            unlink(started.socket)
            kill(started.pid, SIGUSR1)

            await waitUntil(timeout: .seconds(20)) { SocketByHand.isSocket(at: started.socket) }

            #expect(SocketByHand.isSocket(at: started.socket))
            #expect(!window.seen.hasEnded)

            let second = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { second.client.processes?.shell == shell }

            #expect(second.client.processes?.shell == shell)

            second.client.terminate()
            second.client.close()

            #expect(await isGone(started.pid))
        }
    }

    // MARK: Its last words

    /// The session does not exit before what it said last has left, also when its
    /// window is slow to read. The test is the window, by hand: it has the session
    /// show more than a socket holds and reads none of it, sends what cannot be
    /// read, and only then reads. The reason the session ended the connection with
    /// is the last thing it wrote, behind everything the socket had no room for. A
    /// session that exited once its window was gone would have taken that with it.
    @Test func whatTheSessionSaysLastIsReadAlsoByAWindowThatReadsLate() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let descriptor = try sandbox.connect(to: started.socket)
            let shown = Array(repeating: UInt8(ascii: "x"), count: 900 << 10)
            var frames = WindowRequest.hello(.current).frames + WindowRequest.show(shown).frames

            defer {
                close(descriptor)
            }

            DescriptorFlags.setNoSigPipe(descriptor)

            // More than the connection holds in both directions together, so the
            // session has part of it still to write when it reads what follows.
            #expect(shown.count > 2 * SessionSocket.bufferSize)

            DescriptorPipes.write(WireFrame.encoded(frames), to: descriptor)

            await waitUntil(timeout: .seconds(20)) { DescriptorPipes.bytesWaiting(on: descriptor) > 4096 }

            #expect(DescriptorPipes.bytesWaiting(on: descriptor) > 4096)

            // A second hello is what cannot be read here.
            frames = WindowRequest.hello(.current).frames
            DescriptorPipes.write(WireFrame.encoded(frames), to: descriptor)

            // The session is given a moment to exit too early, which it must not.
            try await Task.sleep(for: .milliseconds(500))

            let (arrived, ended) = await DescriptorPipes.readToEnd(of: descriptor)
            var reader = WireFrameReader()
            let events = try reader.read(arrived).events(emulator: EmulatorIdentity.current)

            #expect(ended)
            #expect(reader.isBetweenFrames)
            #expect(events.first == .hello(.session))
            #expect(events.contains(.output(.appPrinted(shown))))
            #expect(events.last == .closed(WireClose(.helloRepeated)))
            #expect(await isGone(started.pid))
        }
    }

    // MARK: The bridge

    private let launcher = SessionBridgeLauncher(executable: (try? SessionSandbox.toolPath()).map { URL(fileURLWithPath: $0) })

    /// `zutto-session connect` carries the protocol between its standard input and
    /// output and a session's socket: what the window shows comes back through it,
    /// and when the window lets go, the bridge ends with success and the session,
    /// which has no shell, ends too.
    @Test func bridgeCarriesTheProtocolToASessionsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let bridge = try launcher.start(["connect", started.socket])
            let client = SessionClient(transport: launcher.transport(to: bridge))
            let seen = SeenOutputs(client)

            client.resize(to: .sample)
            client.show(bytes("\u{1B}]2;through the bridge\u{07}"))

            await waitUntil(timeout: .seconds(20)) { seen.outputs.count == 2 }

            #expect(seen.outputs == [
                .appPrinted(bytes("\u{1B}]2;through the bridge\u{07}")),
                .titleChanged("through the bridge"),
            ])

            client.close()

            #expect(await bridge.ended.value == .exited(EXIT_SUCCESS))
            #expect(await isGone(started.pid))
        }
    }

    /// With no session behind the socket the bridge says so by its status, which is
    /// how a remote host that was reached says that the session is gone.
    @Test func bridgeToASocketNobodyListensOnExitsWithItsOwnStatus() async throws {
        try await SessionSandbox.run { sandbox in
            let bridge = try launcher.start(["connect", sandbox.newSocket()])

            #expect(await bridge.ended.value == .exited(EX_UNAVAILABLE))

            close(bridge.reading)
            close(bridge.writing)
        }
    }
}
