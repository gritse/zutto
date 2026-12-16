//
//  SessionDaemonProgramTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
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

    /// The session is the daemon's child, and has whoever answers for the daemon
    /// answer for it to the system's privacy: a launch agent answers for itself, and
    /// a daemon a test started has the app the tests run in.
    @Test func sessionIsTheDaemonsChildRunsTheAgentsProgramAndAnswersForItself() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startCatalogDaemon()
            let daemon = started.daemon
            let session = try await sandbox.startSession(with: started)

            #expect(SessionSandbox.parent(of: session.pid) == daemon.pid)
            // A session and a process group of its own, which no signal to the
            // daemon's reaches.
            #expect(getsid(session.pid) == session.pid)
            #expect(getpgid(session.pid) == session.pid)
            #expect(SystemByHand.answers(for: session.pid, as: session.pid))
            #expect(resolved(SystemByHand.executablePath(of: session.pid)) == resolved(SessionSandbox.agentProgram))
            #expect(SocketByHand.mode(of: session.socket).map { $0 & 0o777 } == 0o600)
        }
    }

    @Test func windowTypesIntoAProgramInASessionTheDaemonStarted() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startCatalogDaemon()
            let daemon = started.daemon
            let session = try await sandbox.startSession(with: started)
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
            #expect(SystemByHand.answers(for: cat, as: session.pid))
        }
    }

    /// The daemon can be killed, crash or be stopped by the system: its sessions
    /// run on, as nobody's children, and still answer.
    @Test func sessionOutlivesADaemonThatIsKilledAndStillAnswers() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startCatalogDaemon()
            let daemon = started.daemon
            let session = try await sandbox.startSession(with: started)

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
            let started = try await sandbox.startCatalogDaemon()
            let daemon = started.daemon
            let session = try await sandbox.startSession(with: started)

            #expect(SessionSocket.endSession(at: session.socket) == session.pid)
            #expect(await isGone(session.pid))
            #expect(daemon.process.isRunning)
        }
    }

    @Test func sigtermEndsTheDaemonWithItsStatusAndLeavesItsSessions() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startCatalogDaemon()
            let daemon = started.daemon
            let session = try await sandbox.startSession(with: started)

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
            #expect(String(decoding: run.errors, as: UTF8.self) == SessionSandbox.agentUsage)
        }
    }
}
