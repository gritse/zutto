//
//  SessionProgramTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The real `hangar-session`, with the window played by hand: `start` leaves a session
/// that is nobody's child, by its socket's path and by a name, a test connects to it
/// as one window after another and speaks the protocol in frames, signals end it and
/// have it make its socket again, and `connect` carries the protocol over its
/// standard input and output.
///
/// Nothing of the app is here, so these run wherever the session side builds: on
/// macOS with the tool that is built beside the tests, on Linux with the one the tests are pointed at.
/// The same program with a tab's client as the window is in `SessionToolTests`.
///
/// A session outlives the test that started it, so every test runs inside
/// `SessionSandbox.run`, which ends what the test started and removes its sockets.
///
/// No shell is started. `/bin/cat` stands for one that stays, and `/bin/ls` in
/// `/dev/fd` shows what a program in a session was started with.
///
/// The tests run one after the other: each starts processes.
@Suite(.serialized)
@MainActor
struct SessionProgramTests {
    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// A window played by hand, and the transport under it, which a test closes to
    /// go without a word.
    private struct Window {
        let peer: WirePeer
        let transport: any WireTransport

        /// What the session handed this window so far, in order.
        var outputs: [RelayOutput] {
            let events = (try? peer.events()) ?? []

            return events.compactMap { event in
                guard case .output(let output) = event else {
                    return nil
                }

                return output
            }
        }

        /// What the program in the session printed for this window, as text.
        var printed: String {
            var printed: [UInt8] = []

            for case .shellPrinted(let bytes, _) in outputs {
                printed += bytes
            }

            return String(decoding: printed, as: UTF8.self)
        }

        /// The process of the session's shell as this window was last told, or
        /// `nil` when it was told none.
        var shell: pid_t? {
            var shell: pid_t?

            for case .processesChanged(let processes) in outputs {
                shell = processes?.shell
            }

            return shell
        }

        /// The first paint the session sent this window, if it sent one.
        var paint: RelayPaint? {
            for case .painted(let paint) in outputs {
                return paint
            }

            return nil
        }

        /// What the session ended the connection with, if it did.
        var closed: WireClose? {
            guard case .closed(let close) = try? peer.events().last else {
                return nil
            }

            return close
        }
    }

    /// Connects to a session's socket and says `hello`, as a window does first.
    private func connectWindow(on socket: String, in sandbox: SessionSandbox) throws -> Window {
        let transport = try sandbox.transport(to: socket)
        let window = Window(peer: WirePeer(transport), transport: transport)

        window.peer.send(.hello(.current))

        return window
    }

    /// Has the session run `/bin/cat` where a shell would be, and waits until the
    /// window is told its process.
    private func startCat(through window: Window, in sandbox: SessionSandbox) async throws -> pid_t {
        window.peer.send(.resize(.sample))
        window.peer.send(.start(ShellStart(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")))

        await waitUntil(timeout: .seconds(20)) { (window.shell ?? 0) > 0 }

        let shell = try #require(window.shell)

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
    @Test func startByPathLeavesASessionThatIsNobodysChildAndListens() async throws {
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

            let window = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { window.peer.frameCount >= 2 }

            // Its hello, and what its shell is to the system: nothing yet.
            #expect(try window.peer.events() == [.hello(.current), .output(.processesChanged(nil))])

            window.peer.send(.close)
            window.peer.close()

            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
        }
    }

    /// Asked for by a name, the session listens on the socket of that name in the
    /// folder the variable names, which it makes for the person alone, and `connect`
    /// finds it there by the same name.
    @Test func startByNameListensInTheFolderTheVariableNames() async throws {
        try await SessionSandbox.run { sandbox in
            let above = try TemporaryFolder()
            let folder = above.url.path + "/f"
            let started = try await sandbox.start(named: "a1", in: folder)

            #expect(started.socket == folder + "/a1")
            #expect(SocketByHand.mode(of: folder) == S_IFDIR | 0o700)
            #expect(SocketByHand.isSocket(at: started.socket))
            #expect(getsid(started.pid) == started.pid)

            let bridge = try startBridge(["connect", "a1"], environment: [SessionFolder.variable: folder], in: sandbox)

            bridge.window.peer.send(.hello(.current))

            await waitUntil(timeout: .seconds(20)) { bridge.window.peer.frameCount >= 2 }

            #expect(try bridge.window.peer.events() == [.hello(.current), .output(.processesChanged(nil))])

            bridge.window.peer.send(.close)
            bridge.window.peer.close()

            #expect(await bridge.status.value == EXIT_SUCCESS)
            #expect(await isGone(started.pid))
        }
    }

    /// A path that does not fit an address is said so, with its length and what
    /// fits on this system, and nothing is started.
    @Test func startWithAPathThatIsTooLongSaysSo() async throws {
        try await SessionSandbox.run { sandbox in
            let longest = SessionSocket.maxPathLength
            let path = SocketByHand.path(of: longest + 1, in: SessionSandbox.folder)
            let run = try await sandbox.runTool(["start", path])

            #expect(run.status == EX_USAGE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self)
                == "hangar-session: the socket's path is \(longest + 1) bytes long, and at most \(longest) fit\n")
        }
    }

    /// A socket a session listens on is left to that session, and `start` says so
    /// with a status of its own: whoever asked has a session there, and can connect
    /// to it.
    ///
    /// That the first session then still takes a connection is not asked here: on
    /// macOS the second `start` finds out that something listens by connecting, which
    /// a session that has no window and no shell yet can take for a window that came
    /// and went (#17). On Linux nothing connects (X-135, X-144).
    @Test func startOnASocketASessionListensOnSaysSoAndLeavesThatSession() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let run = try await sandbox.runTool(["start", started.socket])

            #expect(run.status == SessionExitStatus.listensAlready)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == "hangar-session: a session listens there already\n")
            #expect(SessionSandbox.isAlive(started.pid))
        }
    }

    /// Asked for by a name a second time, as an app does that did not hear how its
    /// first `start` went.
    @Test func startByANameASessionHasSaysSoAndLeavesThatSession() async throws {
        try await SessionSandbox.run { sandbox in
            let above = try TemporaryFolder()
            let folder = above.url.path + "/f"
            let started = try await sandbox.start(named: "a1", in: folder)
            let run = try await sandbox.runTool(["start", "a1"], environment: [SessionFolder.variable: folder])

            #expect(run.status == SessionExitStatus.listensAlready)
            #expect(run.output.isEmpty)
            #expect(SessionSandbox.isAlive(started.pid))
        }
    }

    /// A session that cannot listen for any other reason is said with another
    /// status: nothing is there to connect to.
    @Test func startInAFolderThatIsNoFolderOfThePersonsAloneFailsWithAnotherStatus() async throws {
        try await SessionSandbox.run { sandbox in
            let above = try TemporaryFolder()
            let folder = above.url.path + "/f"

            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o755])

            let run = try await sandbox.runTool(["start", "a1"], environment: [SessionFolder.variable: folder])

            #expect(run.status == SessionExitStatus.noSession)
            #expect(run.output.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: folder + "/a1"))
        }
    }

    @Test(arguments: [["stdio"], ["start", "not/a/name"], []])
    func anythingElseIsAnsweredWithTheUsage(arguments: [String]) async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runTool(arguments)

            #expect(run.status == EX_USAGE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == SessionCommand.usage)
        }
    }

    // MARK: A session and its windows

    /// The window goes without a word, as an app that quits or crashes does, and the
    /// program in the session runs on. The next window is told which process that
    /// is, is painted with what was printed meanwhile, and types into the same
    /// program. Ending the shell and letting go then leaves no process and no socket.
    @Test func programOutlivesAWindowThatGoesAndTheNextWindowFindsIt() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let first = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: first, in: sandbox)

            first.peer.send(.write(bytes("typed before\r")))

            await waitUntil(timeout: .seconds(20)) { first.printed.contains("typed before") }

            first.transport.close()

            await waitUntil { first.peer.hasEnded }

            let second = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { second.shell == shell }

            #expect(second.shell == shell)
            #expect(SessionSandbox.isAlive(shell))
            #expect(SessionSandbox.isAlive(started.pid))

            second.peer.send(.resize(.sample))
            second.peer.send(.attach)

            await waitUntil(timeout: .seconds(20)) { second.paint != nil }

            let paint = try #require(second.paint)

            #expect(ViewlessTerminal.painted(with: paint).screen.contains("typed before"))

            second.peer.send(.write(bytes("x")))

            await waitUntil(timeout: .seconds(20)) { second.printed.contains("x") }

            #expect(second.printed == "x")

            second.peer.send(.terminate)
            second.peer.send(.close)
            second.peer.close()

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

            // The first window is told. Its connection's end is not waited for: on
            // macOS the program in the session holds a copy of that connection
            // (#102), so the end comes only when the program does.
            await waitUntil(timeout: .seconds(20)) { first.closed == .replacedByAnotherWindow && second.shell == shell }

            #expect(first.closed == .replacedByAnotherWindow)
            #expect(second.shell == shell)
            #expect(second.closed == nil)

            second.peer.send(.terminate)
            second.peer.send(.close)
            second.peer.close()

            #expect(await isGone(started.pid))
        }
    }

    /// What a program in a session is started with: the pty on its standard three,
    /// and nothing of the session's, neither its socket nor the window's connection
    /// nor what watches them. `/bin/ls` in `/dev/fd` lists its own descriptors: the
    /// three, and what it opens to read the folder. A descriptor the session did
    /// not close when it started the program is one more, and would keep a window
    /// from reading the session's end for as long as that program runs.
    ///
    /// On macOS the program gets two more, and the test says so as a known issue
    /// (#102): `FileHandle` watches a duplicate of the listening socket and of the
    /// window's connection, made without close-on-exec. Once that is fixed the
    /// known issue no longer happens, this test fails, and the marking goes.
    @Test func programInASessionHoldsNothingOfTheSessions() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)

            window.peer.send(.resize(.sample))
            window.peer.send(.start(ShellStart(executable: "/bin/ls", environment: ["LANG=C"], name: "ls", directory: "/dev/fd")))

            await waitUntil(timeout: .seconds(30)) { window.outputs.contains(.shellExited(code: 0)) }

            let listed = window.printed.split { !$0.isNumber }.compactMap { Int($0) }

            #expect(window.outputs.last == .shellExited(code: 0))

            withKnownIssue("#102: a shell in a session inherits the session's socket and the window's connection on macOS") {
                #expect(listed.count == SystemByHand.descriptorsLsHasOfItsOwn, "ls printed \(window.printed.debugDescription)")
            } when: {
                SystemByHand.watchLeavesADescriptorToWhatIsStarted
            }

            window.peer.send(.close)
            window.peer.close()

            #expect(await isGone(started.pid))
        }
    }

    /// A window that names no shell gets the one `SHELL` names where the session
    /// runs, started under a name with a dash in front, as a login shell is. Here
    /// that is `/bin/cat`, which hands back what is typed. The session was started
    /// with no home folder in its environment, so the folder is the account's.
    @Test func startThatNamesNoShellRunsTheOneTheSessionsEnvironmentNames() async throws {
        try await SessionSandbox.run { sandbox in
            let socket = sandbox.newSocket()
            let run = try await sandbox.runTool(["start", socket], environment: ["SHELL": "/bin/cat"])
            let pid = try #require(pid_t(String(decoding: run.output, as: UTF8.self).trimmingCharacters(in: .newlines)))
            let window = try connectWindow(on: socket, in: sandbox)

            window.peer.send(.resize(.sample))
            window.peer.send(.start(ShellStart(terminalEnvironment: ["TERM=xterm-256color"])))

            await waitUntil(timeout: .seconds(20)) { (window.shell ?? 0) > 0 }

            let shell = try #require(window.shell)

            sandbox.note(shell: shell, running: "cat")

            window.peer.send(.write(bytes("chosen on the host\r")))

            await waitUntil(timeout: .seconds(20)) { window.printed.contains("chosen on the host") }

            // Asked once the program answered: its process is told as soon as it is
            // made, a moment before it has become the program.
            #expect(window.printed.contains("chosen on the host"))
            #expect(SystemByHand.executablePath(of: shell)?.hasSuffix("/cat") == true)

            window.peer.send(.terminate)
            window.peer.send(.close)
            window.peer.close()

            #expect(await isGone(shell))
            #expect(await isGone(pid))
        }
    }

    // MARK: Signals

    /// SIGTERM means "end the session": its window is told so, its shell ends, and
    /// its socket is removed.
    @Test func sigtermEndsTheSessionItsShellAndItsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: window, in: sandbox)

            SystemByHand.kill(started.pid, SIGTERM)

            await waitUntil(timeout: .seconds(20)) { window.peer.hasEnded }

            #expect(window.closed == .sessionTerminated)
            #expect(await isGone(shell))
            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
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
            SystemByHand.kill(started.pid, SIGUSR1)

            await waitUntil(timeout: .seconds(20)) { SocketByHand.isSocket(at: started.socket) }

            #expect(SocketByHand.isSocket(at: started.socket))
            #expect(!window.peer.hasEnded)

            let second = try connectWindow(on: started.socket, in: sandbox)

            await waitUntil(timeout: .seconds(20)) { second.shell == shell }

            #expect(second.shell == shell)

            second.peer.send(.terminate)
            second.peer.send(.close)
            second.peer.close()

            #expect(await isGone(started.pid))
        }
    }

    /// A session that is killed leaves its socket's file, on which nobody listens:
    /// `connect` says so by its status, and the next `start` listens there.
    @Test func socketOfASessionThatWasKilledIsListenedOnAgain() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()

            SystemByHand.kill(started.pid, SIGKILL)

            #expect(await isGone(started.pid))
            #expect(SocketByHand.isSocket(at: started.socket))

            let bridge = try await sandbox.runTool(["connect", started.socket])

            #expect(bridge.status == EX_UNAVAILABLE)
            #expect(String(decoding: bridge.errors, as: UTF8.self) == "hangar-session: no session listens on \(started.socket)\n")

            // Nothing is there to end either, and what is at the path is left.
            let end = try await sandbox.runTool(["end", started.socket])

            #expect(end.status == SessionExitStatus.noSession)
            #expect(SocketByHand.isSocket(at: started.socket))

            let again = try await sandbox.start(on: started.socket)

            #expect(again.pid != started.pid)

            let connection = try sandbox.connect(to: started.socket)

            defer {
                close(connection)
            }

            #expect(SessionSocket.peer(of: connection)?.pid == again.pid)
        }
    }

    // MARK: Ending a session by its socket

    /// `end` tells the session behind a socket to end, and prints which process
    /// that was: the session ends its shell, removes its socket and is gone. This
    /// is how a session on another machine is ended that no window speaks to.
    @Test func endByPathEndsTheSessionItsShellAndItsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: window, in: sandbox)

            // The window goes without a word, as an app that quits: the shell runs on.
            window.transport.close()

            await waitUntil { window.peer.hasEnded }

            let run = try await sandbox.runTool(["end", started.socket])

            #expect(run.status == SessionExitStatus.done)
            #expect(String(decoding: run.output, as: UTF8.self) == "\(started.pid)\n")
            #expect(run.errors.isEmpty)
            #expect(await isGone(shell))
            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
        }
    }

    /// Asked by the session's name, as the app asks a machine it reaches through
    /// `ssh`. A second `end` finds nothing, and says so with the status that also
    /// means "the session is gone" for `connect`.
    @Test func endByNameEndsTheSessionAndASecondEndFindsNothing() async throws {
        try await SessionSandbox.run { sandbox in
            let above = try TemporaryFolder()
            let folder = above.url.path + "/f"
            let started = try await sandbox.start(named: "a1", in: folder)
            let environment = [SessionFolder.variable: folder]

            let run = try await sandbox.runTool(["end", "a1"], environment: environment)

            #expect(run.status == SessionExitStatus.done)
            #expect(String(decoding: run.output, as: UTF8.self) == "\(started.pid)\n")
            #expect(await isGone(started.pid))
            #expect(!FileManager.default.fileExists(atPath: started.socket))

            let again = try await sandbox.runTool(["end", "a1"], environment: environment)

            #expect(again.status == SessionExitStatus.noSession)
            #expect(again.output.isEmpty)
            #expect(String(decoding: again.errors, as: UTF8.self) == "hangar-session: no session listens on \(started.socket)\n")
        }
    }

    /// A window that is connected when its session is told to end hears the end of
    /// its connection, and the shell is gone with the session.
    @Test func endOfASessionWithAWindowEndsThatWindowsConnection() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let window = try connectWindow(on: started.socket, in: sandbox)
            let shell = try await startCat(through: window, in: sandbox)

            let run = try await sandbox.runTool(["end", started.socket])

            #expect(run.status == SessionExitStatus.done)

            await waitUntil(timeout: .seconds(20)) { window.peer.hasEnded }

            #expect(window.peer.hasEnded)
            #expect(await isGone(shell))
            #expect(await isGone(started.pid))
        }
    }

    @Test func endWithNoSessionBehindTheSocketSaysSoByItsStatus() async throws {
        try await SessionSandbox.run { sandbox in
            let socket = sandbox.newSocket()
            let run = try await sandbox.runTool(["end", socket])

            #expect(run.status == SessionExitStatus.noSession)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == "hangar-session: no session listens on \(socket)\n")
        }
    }

    // MARK: The bridge

    /// `hangar-session connect`, started with pipes where a terminal would be, and
    /// the window at the other ends of them.
    private struct Bridge {
        let window: Window

        /// What the program exited with.
        let status: Task<Int32, Never>
    }

    private func startBridge(_ arguments: [String], environment: [String: String] = [:], in sandbox: SessionSandbox) throws -> Bridge {
        let toTool = DescriptorPipes.pipe()
        let fromTool = DescriptorPipes.pipe()
        let (statuses, exited) = AsyncStream.makeStream(of: Int32.self)
        let program = Process()

        program.executableURL = URL(fileURLWithPath: sandbox.tool)
        program.arguments = arguments
        program.environment = ToolRun.usualEnvironment.merging(environment) { _, named in named }
        program.standardInput = FileHandle(fileDescriptor: toTool.reading, closeOnDealloc: false)
        program.standardOutput = FileHandle(fileDescriptor: fromTool.writing, closeOnDealloc: false)
        program.standardError = FileHandle.nullDevice

        program.terminationHandler = { program in
            exited.yield(program.terminationStatus)
            exited.finish()
        }

        try program.run()

        // The program alone holds its ends: when it is gone, the pipes end.
        close(toTool.reading)
        close(fromTool.writing)

        let transport = DescriptorTransport(reading: fromTool.reading, writing: toTool.writing)

        let status = Task {
            for await status in statuses {
                return status
            }

            return -1
        }

        return Bridge(window: Window(peer: WirePeer(transport), transport: transport), status: status)
    }

    /// `connect` carries the protocol between its standard input and output and a
    /// session's socket: what the window shows comes back through it, and when the
    /// window lets go, the bridge ends with success and the session, which has no
    /// shell, ends too.
    @Test func connectCarriesTheProtocolToASessionsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let bridge = try startBridge(["connect", started.socket], in: sandbox)
            let title = bytes("\u{1B}]2;through the bridge\u{07}")

            bridge.window.peer.send(.hello(.current))
            bridge.window.peer.send(.resize(.sample))
            bridge.window.peer.send(.show(title))

            await waitUntil(timeout: .seconds(20)) { bridge.window.outputs.count == 3 }

            #expect(bridge.window.outputs == [.processesChanged(nil), .appPrinted(title), .titleChanged("through the bridge")])

            bridge.window.peer.send(.close)
            bridge.window.peer.close()

            #expect(await bridge.status.value == EXIT_SUCCESS)
            #expect(await isGone(started.pid))
        }
    }

    /// `connect` with nothing to read, the null device on its standard input, sees
    /// that its input has ended, lets go and ends, by itself and with success. It
    /// must not hold the session it connected to: on Linux nothing says when a
    /// device can be read, and `connect` once stayed for good. What the session
    /// says first may or may not have come through by then, and whether the session
    /// took the connection for a window is a matter of a moment: neither is asked.
    @Test func connectWithTheNullDeviceAsItsInputEnds() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start()
            let run = try await sandbox.runTool(["connect", started.socket])

            #expect(run.status == EXIT_SUCCESS)
            #expect(run.errors.isEmpty)
        }
    }

    /// With no session behind the socket `connect` says so, by its status and in a
    /// line: how a machine that was reached says that the session is gone.
    @Test func connectToASocketNobodyListensOnExitsWithItsOwnStatus() async throws {
        try await SessionSandbox.run { sandbox in
            let socket = sandbox.newSocket()
            let run = try await sandbox.runTool(["connect", socket])

            #expect(run.status == EX_UNAVAILABLE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == "hangar-session: no session listens on \(socket)\n")
        }
    }

    /// A socket in a folder this user may not enter cannot be connected to, and may
    /// have a session behind it all the same: `connect` and `end` say so with a
    /// status that is not the one for "no session listens", by which whoever asked
    /// would start a second session beside it.
    @Test(arguments: ["connect", "end"])
    func socketInAFolderThatMayNotBeEnteredIsNotSaidToBeGone(command: String) async throws {
        // Whoever may do everything enters the folder too, and finds nothing in it.
        guard getuid() != 0 else {
            return
        }

        try await SessionSandbox.run { sandbox in
            let above = try TemporaryFolder()
            let folder = above.url.path + "/f"

            try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o000])

            defer {
                try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
            }

            let run = try await sandbox.runTool([command, folder + "/s"])

            #expect(run.status == SessionExitStatus.systemFailure)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == "hangar-session: connect failed: \(String(cString: strerror(EACCES)))\n")
        }
    }
}
