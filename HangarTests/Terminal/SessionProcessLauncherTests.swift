//
//  SessionProcessLauncherTests.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import Hangar

/// The whole way a tab on the relay takes, with the real `hangar-session` from the app
/// the tests run in: the launcher has a session started that is nobody's child,
/// connects to its socket, finds it again as a launch of the app would, and ends one
/// that cannot be told to end. The test is the window.
///
/// A session outlives the test that started it, so every test that starts one runs
/// inside `SessionSandbox.run`, with the sandbox's launcher, whose sessions are in the
/// tests' own folder.
///
/// No shell is started. Where a test needs a program that stays, it is `/bin/cat`.
///
/// The tests run one after the other: each starts processes.
@Suite(.serialized)
@MainActor
struct SessionProcessLauncherTests {
    private let tab = tabID(1, 1)

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// Has the session run `/bin/cat` where a shell would be, and waits until the
    /// window knows its process.
    private func startCat(through session: any ShellRelaying, in sandbox: SessionSandbox) async throws -> pid_t {
        session.resize(to: .sample)
        session.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

        await waitUntil(timeout: .seconds(20)) { (session.processes?.shell ?? 0) > 0 }

        let shell = try #require(session.processes?.shell)

        sandbox.note(shell: shell, running: "cat")

        return shell
    }

    private func isGone(_ path: String) async -> Bool {
        await waitUntil(timeout: .seconds(20)) { !FileManager.default.fileExists(atPath: path) }

        return !FileManager.default.fileExists(atPath: path)
    }

    // MARK: Starting

    /// `launch` returns at once, before any session is there, and what the tab tells
    /// its session side meanwhile reaches the session once it is: in order, and
    /// answered through the protocol. The session's socket is in the build's folder,
    /// named by the id the tab is handed. Letting go of a session without a shell
    /// ends it.
    @Test func launchedSessionTakesWhatWasToldBeforeItWasThere() async throws {
        try await SessionSandbox.run { sandbox in
            let launched = sandbox.launch(for: tab)
            let socket = sandbox.socket(of: launched.id)
            let seen = SeenOutputs(launched.session)

            #expect(launched.id.build == .tests)
            #expect(socket.hasPrefix(SessionSandbox.folder + "/"))

            launched.session.resize(to: .sample)
            launched.session.show(bytes("\u{1B}]2;told early\u{07}"))

            await waitUntil(timeout: .seconds(20)) { seen.outputs.count == 2 }

            #expect(seen.outputs == [.appPrinted(bytes("\u{1B}]2;told early\u{07}")), .titleChanged("told early")])
            #expect(launched.session.loss == nil)
            #expect(SocketByHand.isSocket(at: socket))

            launched.session.close()

            #expect(await isGone(socket))
        }
    }

    /// Each tab gets a session of its own, on a socket of its own.
    @Test func eachLaunchStartsASessionOfItsOwn() async throws {
        try await SessionSandbox.run { sandbox in
            let first = sandbox.launch(for: tab)
            let second = sandbox.launch(for: tabID(1, 2))
            let seen = [SeenOutputs(first.session), SeenOutputs(second.session)]

            #expect(first.id != second.id)

            // Each session answers its own window: by then it has taken the
            // connection. A window that lets go before its session took the
            // connection is never seen by it, and such a session ends only when
            // the time for a first window has run out.
            first.session.show(bytes("first"))
            second.session.show(bytes("second"))

            await waitUntil(timeout: .seconds(20)) { seen.allSatisfy { !$0.outputs.isEmpty } }

            #expect(seen.map(\.outputs) == [[.appPrinted(bytes("first"))], [.appPrinted(bytes("second"))]])
            #expect(SocketByHand.isSocket(at: sandbox.socket(of: first.id)))
            #expect(SocketByHand.isSocket(at: sandbox.socket(of: second.id)))

            first.session.close()
            second.session.close()

            #expect(await isGone(sandbox.socket(of: first.id)))
            #expect(await isGone(sandbox.socket(of: second.id)))
        }
    }

    /// The tab closed while its session was being started: nobody will connect to
    /// that session, so the launcher tells it to end once it is started, and it
    /// does not wait half a minute for a window that never comes. The session's
    /// process is the one `start` left: it is found by its socket while that is
    /// there, and is gone, with the socket, well within that half minute.
    @Test func sessionOfATabThatClosedMeanwhileIsEndedByTheLauncher() async throws {
        try await SessionSandbox.run { sandbox in
            let launched = sandbox.launch(for: tab)
            let socket = sandbox.socket(of: launched.id)
            let started = ContinuousClock.now

            launched.session.close()

            // The socket comes and goes within a moment, so a look may miss it:
            // what is waited for is that it is gone once `start` has had its time.
            await waitUntil(timeout: .seconds(20)) {
                ContinuousClock.now - started > .seconds(2) && !FileManager.default.fileExists(atPath: socket)
            }

            #expect(!FileManager.default.fileExists(atPath: socket))
            #expect(ContinuousClock.now - started < .seconds(20))
        }
    }

    // MARK: No session

    /// Why no session could be started is what the session side is lost for.
    private func lossOfALaunch(with launcher: SessionProcessLauncher) async -> SessionLoss? {
        let launched = launcher.launch(for: tab)
        let seen = SeenOutputs(launched.session)

        await waitUntil(timeout: .seconds(20)) { seen.hasEnded }

        return launched.session.loss
    }

    @Test func launcherWithoutTheProgramSaysThatItIsMissing() async {
        let launcher = SessionProcessLauncher(executable: nil, build: .tests)

        #expect(await lossOfALaunch(with: launcher) == .couldNotStart(.missingExecutable))
    }

    @Test func programThatIsNotThereCannotBeStarted() async {
        let nowhere = URL(fileURLWithPath: "/nonexistent/hangar-session")
        let launcher = SessionProcessLauncher(executable: nowhere, build: .tests)

        guard case .couldNotStart(.spawn(let reason)) = await lossOfALaunch(with: launcher) else {
            Issue.record("The failure was to be one of starting")
            return
        }

        #expect(!reason.isEmpty)
    }

    /// A program that ends without having started a session is said with its status.
    @Test func programThatFailsIsSaidWithItsStatus() async {
        let launcher = SessionProcessLauncher(executable: URL(fileURLWithPath: "/usr/bin/false"), build: .tests)

        #expect(await lossOfALaunch(with: launcher) == .couldNotStart(.startFailed(status: 1, message: "")))
    }

    /// A temporary folder so deep that the socket's path does not fit an address:
    /// nothing is started, and the tab is told why.
    @Test func socketWhosePathDoesNotFitIsNotStarted() async throws {
        let deep = "/tmp/" + String(repeating: "d", count: 80)
        let program = try #require(Bundle.main.url(forAuxiliaryExecutable: "hangar-session"))
        let launcher = SessionProcessLauncher(executable: program, sockets: SessionSockets(base: deep), build: .tests)

        guard case .couldNotStart(.pathTooLong(let bytes)) = await lossOfALaunch(with: launcher) else {
            Issue.record("The failure was to be the length of the path")
            return
        }

        #expect(bytes > SessionSocket.maxPathLength)
        #expect(!FileManager.default.fileExists(atPath: deep))
    }

    // MARK: Finding a session again

    /// The window lets go, as an app that quits does, and the program in the session
    /// runs on. The launcher finds the session again by its id, as the next launch
    /// does: the session side it hands back is told which process the shell is, and
    /// is painted.
    @Test func sessionIsFoundAgainAfterItsWindowLetGo() async throws {
        try await SessionSandbox.run { sandbox in
            let launched = sandbox.launch(for: tab)
            let shell = try await startCat(through: launched.session, in: sandbox)

            // Quitting is letting go alone: the shell is not told to end.
            launched.session.close()

            let found = sandbox.launcher.rejoin(launched.id, for: tab)
            let seen = SeenOutputs(found)

            await waitUntil(timeout: .seconds(20)) { found.processes?.shell == shell }

            #expect(found.processes?.shell == shell)
            #expect(found.loss == nil)

            found.attach()

            await waitUntil(timeout: .seconds(20)) { !seen.outputs.isEmpty }

            guard case .painted = try #require(seen.outputs.first) else {
                Issue.record("A paint was to come first, but \(seen.outputs) did")
                return
            }

            found.terminate()
            found.close()

            #expect(await isGone(sandbox.socket(of: launched.id)))
        }
    }

    /// Nothing is at the socket's path: the session is gone, which the session side
    /// says from the start.
    @Test func sessionThatIsGoneIsLostAsUnreachable() async throws {
        try await SessionSandbox.run { sandbox in
            let gone = SessionID(build: .tests, uuid: UUID())
            let found = sandbox.launcher.rejoin(gone, for: tab)
            let seen = SeenOutputs(found)

            #expect(found.loss == .unreachable)

            await waitUntil { seen.hasEnded }

            #expect(seen.hasEnded)
            #expect(!found.isRunning)
        }
    }

    /// The session was killed, and its socket's file stayed behind: the session is
    /// gone all the same, and the file is removed, because nobody will listen there.
    @Test func socketThatASessionLeftBehindIsRemovedAndTheSessionIsGone() async throws {
        try await SessionSandbox.run { sandbox in
            let gone = SessionID(build: .tests, uuid: UUID())
            let socket = sandbox.socket(of: gone)

            sandbox.note(gone)
            mkdir(SessionSandbox.folder, 0o700)
            try SocketByHand.leaveStaleSocket(at: socket)

            let found = sandbox.launcher.rejoin(gone, for: tab)

            #expect(found.loss == .unreachable)
            #expect(!FileManager.default.fileExists(atPath: socket))
        }
    }

    /// A file that is no socket is at the session's path, as a tool that tidies up
    /// might leave: no session is behind it, so the session is gone, the file is
    /// removed, and the tab gets a new session and not a line that never goes away.
    @Test func fileThatIsNoSocketAtTheSessionsPathIsASessionThatIsGone() async throws {
        try await SessionSandbox.run { sandbox in
            let gone = SessionID(build: .tests, uuid: UUID())
            let socket = sandbox.socket(of: gone)

            sandbox.note(gone)
            mkdir(SessionSandbox.folder, 0o700)

            #expect(FileManager.default.createFile(atPath: socket, contents: nil))

            let found = sandbox.launcher.rejoin(gone, for: tab)

            #expect(found.loss == .unreachable)
            #expect(!FileManager.default.fileExists(atPath: socket))
        }
    }

    /// Something listens there, takes the connection and says nothing, as a session
    /// whose process is stopped does: after a while the session is lost as one that
    /// cannot be spoken to.
    @Test func sessionThatSaysNothingIsLostAsOneThatCannotBeSpokenTo() async throws {
        try await SessionSandbox.run { sandbox in
            let silent = SessionID(build: .tests, uuid: UUID())
            let listener = try SessionListener(path: sandbox.socket(of: silent))

            defer {
                listener.close()
            }

            let program = try #require(Bundle.main.url(forAuxiliaryExecutable: "hangar-session"))
            let launcher = SessionProcessLauncher(executable: program, build: .tests, helloTimeout: .milliseconds(100))
            let found = launcher.rejoin(silent, for: tab)
            let seen = SeenOutputs(found)

            #expect(found.loss == nil)

            await waitUntil { seen.hasEnded }

            #expect(found.loss == .protocolError)

            for descriptor in listener.acceptWaiting() {
                close(descriptor)
            }
        }
    }

    // MARK: Ending a session by its process

    /// A session that cannot be told to end through the protocol is told with
    /// SIGTERM, to the process at the other end of its socket: its window loses it,
    /// its shell ends, and its socket is removed.
    @Test func sessionIsEndedByTheProcessBehindItsSocket() async throws {
        try await SessionSandbox.run { sandbox in
            let launched = sandbox.launch(for: tab)
            let seen = SeenOutputs(launched.session)
            let shell = try await startCat(through: launched.session, in: sandbox)

            sandbox.launcher.end(launched.id)

            await waitUntil(timeout: .seconds(20)) { seen.hasEnded }

            // Another connection took the session's window first, and then the
            // session was told to end: either is what this side may have read.
            #expect(launched.session.loss == .replaced || launched.session.loss == .sessionEnded)
            #expect(await isGone(sandbox.socket(of: launched.id)))

            await waitUntil(timeout: .seconds(20)) { !SessionSandbox.isAlive(shell) }

            #expect(!SessionSandbox.isAlive(shell))
        }
    }

    /// With nothing at the socket's path there is nobody to end, and nothing happens.
    @Test func endingASessionThatIsGoneDoesNothing() async throws {
        try await SessionSandbox.run { sandbox in
            sandbox.launcher.end(SessionID(build: .tests, uuid: UUID()))
        }
    }

    /// The app's own program is where the tests run, and `hangar-session` beside it.
    @Test func programComesInsideTheApp() throws {
        let program = try #require(Bundle.main.url(forAuxiliaryExecutable: "hangar-session"))
        let app = try #require(Bundle.main.executableURL)

        let folder = program.deletingLastPathComponent().resolvingSymlinksInPath().path
        let appFolder = app.deletingLastPathComponent().resolvingSymlinksInPath().path

        #expect(folder == appFolder, "hangar-session is in \(folder), and the app's program in \(appFolder)")
        #expect(FileManager.default.isExecutableFile(atPath: program.path))
    }
}
