//
//  SessionDaemonProgramTests.swift
//  ZuttoTests
//

import AppKit
import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The real daemon: Zutto Agent's program started with `daemon --socket`, asked over
/// its socket as the app asks it, and the sessions it starts.
///
/// It is a daemon of the test's own, on a socket in the tests' folder and the test's
/// child. The daemon of a build, which the system starts as a launch agent, is never
/// touched: no test bootstraps, starts or stops it.
///
/// A session outlives the test that started it, so every test runs inside
/// `SessionSandbox.run`, which ends what the test started and removes its sockets.
///
/// The tests run one after the other: each starts processes.
@Suite(.serialized)
@MainActor
struct SessionDaemonProgramTests {
    private func isGone(_ pid: pid_t) async -> Bool {
        await waitUntil(timeout: .seconds(20)) { !SessionSandbox.isAlive(pid) }

        return !SessionSandbox.isAlive(pid)
    }

    /// The file a path leads to, with every link on the way followed.
    private func resolved(_ path: String?) -> String? {
        path.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
    }

    /// A daemon that keeps a catalog of its own, its sockets in a folder with a
    /// short path, where its sessions' sockets go too.
    private struct CatalogDaemon {
        let daemon: SessionSandbox.StartedDaemon
        let folder: TemporaryFolder
        let catalog: TemporaryFolder
    }

    private func startDaemon(in sandbox: SessionSandbox, program: String? = nil, folder: TemporaryFolder? = nil, catalog: TemporaryFolder? = nil, socket: String = "d") async throws -> CatalogDaemon {
        let folder = try folder ?? TemporaryFolder.short()
        let catalog = try catalog ?? TemporaryFolder()
        let daemon = try await sandbox.startDaemon(program: program, catalog: catalog.url.path, socket: folder.url.path + "/" + socket)

        return CatalogDaemon(daemon: daemon, folder: folder, catalog: catalog)
    }

    /// Has a daemon start a session, asked of its catalog as a Zutto asks (its
    /// per-build socket's `start` starts none), and keeps it to be ended.
    private func startSession(with started: CatalogDaemon, in sandbox: SessionSandbox) async throws -> SessionSandbox.Started {
        let peer = try await HolderTests.subscriber(of: started.daemon)
        let socket = try await HolderTests.newSession(peer, in: started.folder, sandbox).socket

        // A holder of the catalog's runs its shell and stays: whatever serves its socket
        // is killed afterwards, when it is still the agent's program (the sandbox's own
        // clean-up knows the tool's and the app's names only). It is asked for by its
        // socket then, so that a holder this test did not see in time is ended too.
        let program = URL(fileURLWithPath: SessionSandbox.agentProgram).lastPathComponent

        sandbox.afterwards.append {
            for holder in HolderTests.holders(in: started.folder) where holder.socket == socket {
                if SessionSandbox.isRunning(holder.pid, oneOf: [program]) {
                    SystemByHand.kill(holder.pid, SIGKILL)
                }
            }
        }

        // The list of processes may not have it at once on a busy Mac.
        await waitUntil { HolderTests.holders(in: started.folder).contains { $0.socket == socket } }

        let pid = try #require(HolderTests.holders(in: started.folder).first { $0.socket == socket }?.pid)

        return SessionSandbox.Started(pid: pid, socket: socket)
    }

    @Test func helloNamesTheBuildAndTheProgramTheDaemonRuns() async throws {
        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon()
            let program = SessionSandbox.agentProgram
            let hello = try await daemon.connection.hello()

            #expect(hello.pid == daemon.pid)
            #expect(hello.executable == program)
            #expect(hello.build == ProgramBuild(bundle: Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp)?.text)
            #expect(hello.build != nil)
        }
    }

    /// The session is the daemon's child, and has whoever answers for the daemon
    /// answer for it to the system's privacy: a launch agent answers for itself, and
    /// a daemon a test started has the app the tests run in.
    @Test func sessionIsTheDaemonsChildRunsTheAgentsProgramAndAnswersForItself() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox)
            let daemon = started.daemon
            let session = try await startSession(with: started, in: sandbox)

            #expect(SessionSandbox.parent(of: session.pid) == daemon.pid)
            // A session and a process group of its own, which no signal to the
            // daemon's reaches.
            #expect(getsid(session.pid) == session.pid)
            #expect(getpgid(session.pid) == session.pid)
            #expect(SystemByHand.responsible(of: session.pid) == session.pid)
            #expect(resolved(SystemByHand.executablePath(of: session.pid)) == resolved(SessionSandbox.agentProgram))
            #expect(SocketByHand.mode(of: session.socket).map { $0 & 0o777 } == 0o600)
        }
    }

    /// Neither the daemon nor a session ever becomes an application to the system,
    /// though both are an app's program: one that did would show in the Dock and be
    /// taken for a running app. The app that hosts the tests is one, which shows
    /// that the question is answered here.
    @Test func neitherTheDaemonNorASessionIsAnApplicationToTheSystem() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox)
            let daemon = started.daemon
            let session = try await startSession(with: started, in: sandbox)

            // Both answered, so both are past where an application would be made.
            #expect(try await daemon.connection.hello().pid == daemon.pid)

            let descriptor = try sandbox.connect(to: session.socket)

            await waitUntil(timeout: .seconds(20)) { DescriptorPipes.bytesWaiting(on: descriptor) > 0 }

            close(descriptor)

            #expect(NSRunningApplication(processIdentifier: getpid()) != nil)
            #expect(NSRunningApplication(processIdentifier: daemon.pid) == nil)
            #expect(NSRunningApplication(processIdentifier: session.pid) == nil)
        }
    }

    @Test func windowTypesIntoAProgramInASessionTheDaemonStarted() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox)
            let daemon = started.daemon
            let session = try await startSession(with: started, in: sandbox)
            let client = HolderWindow(transport: try sandbox.transport(to: session.socket), hello: .current)
            let seen = SeenOutputs(client.outputs)

            client.resize(to: .sample)
            client.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

            await waitUntil(timeout: .seconds(20)) { (client.processes?.shell ?? 0) > 0 }

            let cat = try #require(client.processes?.shell)

            sandbox.note(shell: cat, running: "cat")

            // A holder starts its shell by itself and has no window's terminal until one
            // attaches: only then does what the shell prints go on to the window.
            client.attach()
            client.write(Array("zutto\n".utf8)[...])

            await waitUntil(timeout: .seconds(20)) { seen.printed.contains("zutto\r\nzutto") }

            #expect(seen.printed.contains("zutto\r\nzutto"))
            // The session, started disclaimed, answers for the program in it.
            #expect(SystemByHand.responsible(of: cat) == session.pid)
        }
    }

    /// The daemon can be killed, crash or be stopped by the system: its sessions
    /// run on, as nobody's children, and still answer.
    @Test func sessionOutlivesADaemonThatIsKilledAndStillAnswers() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox)
            let daemon = started.daemon
            let session = try await startSession(with: started, in: sandbox)

            SystemByHand.kill(daemon.pid, SIGKILL)

            await waitUntil(timeout: .seconds(20)) { !daemon.process.isRunning && SessionSandbox.parent(of: session.pid) != daemon.pid }

            #expect(SessionSandbox.isAlive(session.pid))
            #expect(SessionSandbox.parent(of: session.pid) == 1)

            let descriptor = try sandbox.connect(to: session.socket)

            // Its hello: it took the connection.
            await waitUntil(timeout: .seconds(20)) { DescriptorPipes.bytesWaiting(on: descriptor) > 0 }

            #expect(DescriptorPipes.bytesWaiting(on: descriptor) > 0)

            close(descriptor)
        }
    }

    /// Nobody asks about a session's end, and the daemon is its parent: a session
    /// that ended must not keep its number until the daemon does.
    @Test func sessionThatEndedLeavesNothingWithTheDaemon() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox)
            let daemon = started.daemon
            let session = try await startSession(with: started, in: sandbox)

            #expect(SessionSocket.endSession(at: session.socket) == session.pid)
            #expect(await isGone(session.pid))
            #expect(daemon.process.isRunning)
        }
    }

    /// A copy of Zutto Agent in a folder of the test's own, as the app makes one
    /// for its daemon: the sessions of its program are the test's alone, where
    /// other tests start sessions of the agent inside the app meanwhile.
    private func copyOfTheAgent(in folder: TemporaryFolder) async throws -> String {
        let agent = Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
        let build = try #require(ProgramBuild(bundle: agent))
        let place = DaemonPlace(build: .tests, agent: build, agents: folder.url.path + "/Agents")

        try await DaemonCopy.make(place, from: agent, isInUse: { _ in false })

        return place.executable
    }

    /// The daemon says how many sessions run from its copy: what the app goes by
    /// before it takes an older copy away.
    @Test func sessionsAreTheOnesOfItsCopyThatStillRun() async throws {
        let folder = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox, program: try await copyOfTheAgent(in: folder))
            let daemon = started.daemon

            #expect(try await daemon.connection.sessions() == 0)

            let first = try await startSession(with: started, in: sandbox)
            _ = try await startSession(with: started, in: sandbox)

            #expect(try await daemon.connection.sessions() == 2)

            #expect(SessionSocket.endSession(at: first.socket) == first.pid)
            #expect(await isGone(first.pid))
            #expect(try await daemon.connection.sessions() == 1)
        }
    }

    /// A daemon that ended and was started again, as the system does after a
    /// crash, still counts the sessions the one before it started, which run on as
    /// nobody's children: an app must not take their copy away.
    @Test func daemonStartedAgainCountsTheSessionsOfTheOneBefore() async throws {
        let folder = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let program = try await copyOfTheAgent(in: folder)
            let started = try await startDaemon(in: sandbox, program: program)
            let first = started.daemon
            let session = try await startSession(with: started, in: sandbox)

            SystemByHand.kill(first.pid, SIGKILL)

            await waitUntil(timeout: .seconds(20)) { SessionSandbox.parent(of: session.pid) == 1 }

            #expect(SessionSandbox.parent(of: session.pid) == 1)

            let second = try await startDaemon(in: sandbox, program: program, folder: started.folder, catalog: started.catalog, socket: "d2").daemon

            #expect(try await second.connection.sessions() == 1)
        }
    }

    @Test func sigtermEndsTheDaemonWithItsStatusAndLeavesItsSessions() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await startDaemon(in: sandbox)
            let daemon = started.daemon
            let session = try await startSession(with: started, in: sandbox)

            SystemByHand.kill(daemon.pid, SIGTERM)

            #expect(await daemon.exitStatus() == SessionDaemon.Status.terminated)
            #expect(!FileManager.default.fileExists(atPath: daemon.socket))
            #expect(SessionSandbox.isAlive(session.pid))
        }
    }

    @Test func secondDaemonOnTheSameSocketExitsAndLeavesTheFirst() async throws {
        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon()
            let second = try await sandbox.runAgent(["daemon", "--socket", daemon.socket])

            #expect(second.status == SessionDaemon.Status.socketTaken)
            #expect(try await daemon.connection.hello().pid == daemon.pid)
        }
    }

    @Test(arguments: [["daemon", "--bogus"], ["daemon", "--socket"], ["daemon", "--socket", "relative"], ["daemon", "start"]])
    func daemonWithWordsItCannotReadSaysHowItIsStartedAndDoesNothing(arguments: [String]) async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runAgent(arguments)

            #expect(run.status == EX_USAGE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == ProgramMode.usageText)
        }
    }
}
