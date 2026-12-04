//
//  SessionSandbox.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import Hangar

/// Where a test starts real sessions, with the `hangar-session` of the app the tests
/// run in, and what ends them afterwards.
///
/// A session is nobody's child and outlives whoever started it: the test, and the
/// test process too. So every test that starts one runs inside `run`, which keeps the
/// process id of each session and each shell the test had, and when the test is done,
/// also when it failed or threw, kills what is still there and removes the sockets.
///
/// The sockets are in a folder that only tests use, `hangar-tests` in the user's
/// temporary folder, beside the app's own `hangar` and `hangar-debug`. A test process
/// that crashed could not clean up after itself, so the first sandbox of each test
/// process first ends what listens in that folder on a socket that is a few minutes
/// old: older than any test runs, so that test processes that run side by side leave
/// each other's sessions alone (`SessionSandbox+Processes.swift`).
@MainActor
final class SessionSandbox {
    /// A session a test started.
    struct Started {
        let pid: pid_t
        let socket: String
    }

    /// Where the sockets of sessions are, as the app has it.
    static let places = SessionSockets()

    /// The folder the tests' sockets are in.
    static let folder = places.base + SessionBuild.tests.folder

    /// A launcher as the app has one, with the bundle's tool, whose sessions go
    /// into the tests' folder. What it starts is ended afterwards when the test
    /// starts it through `launch(for:)` here, or says so with `note(_:)`.
    let launcher: SessionProcessLauncher

    /// Where `hangar-session` is: inside the app the tests run in.
    let tool: String

    /// The processes to end afterwards, each with the program it has to be running
    /// to be ended: a number can be another process's by then.
    private var processes: [pid_t: String] = [:]

    /// The sockets to remove afterwards.
    var sockets: [String] = []

    /// What the sandbox's launcher was asked to start, to let go of afterwards.
    var launched: [LaunchedSession] = []

    static let sessionProgram = "hangar-session"

    private init() throws {
        let program = try #require(Bundle.main.url(forAuxiliaryExecutable: Self.sessionProgram))

        tool = program.path
        launcher = SessionProcessLauncher(executable: program, sockets: Self.places, build: .tests)
    }

    /// Runs a test that starts sessions, and ends them afterwards.
    static func run(_ body: (SessionSandbox) async throws -> Void) async throws {
        await sweptOnce.value

        let sandbox = try SessionSandbox()

        do {
            try await body(sandbox)
        } catch {
            await sandbox.cleanUp()

            throw error
        }

        await sandbox.cleanUp()
    }

    // MARK: What a test does

    /// A path for a new socket in the tests' folder, which is removed afterwards.
    func newSocket() -> String {
        let socket = Self.folder + "/" + UUID().uuidString

        sockets.append(socket)

        return socket
    }

    /// Runs `hangar-session` with these arguments, to its end.
    func runTool(_ arguments: [String]) async throws -> ProcessRun {
        try await ProcessRunner.result(
            of: tool,
            arguments: arguments,
            environment: ProcessInfo.processInfo.environment.filter { !ShellEnvironment.isLeftBehind($0.key) },
            timeout: .seconds(30)
        )
    }

    /// Starts a session with `hangar-session start`, on a new socket.
    func start() async throws -> Started {
        let socket = newSocket()
        let run = try await runTool(["start", socket])
        let printed = String(decoding: run.output, as: UTF8.self)

        #expect(run.status == EXIT_SUCCESS, "start said: \(String(decoding: run.errors, as: UTF8.self))")
        #expect(printed.hasSuffix("\n"))

        let pid = try #require(pid_t(printed.trimmingCharacters(in: .newlines)))

        processes[pid] = Self.sessionProgram

        return Started(pid: pid, socket: socket)
    }

    /// Connects to a session's socket by hand, and keeps the process at its other
    /// end to be ended afterwards.
    ///
    /// - Returns: The connection's descriptor, which is the test's.
    func connect(to socket: String) throws -> Int32 {
        let descriptor = try SessionSocket.connect(to: socket)

        if let peer = SessionSocket.peer(of: descriptor) {
            processes[peer.pid] = Self.sessionProgram
        }

        return descriptor
    }

    /// The window's end of a new connection to a session.
    func transport(to socket: String) throws -> DescriptorTransport {
        try #require(DescriptorTransport(socket: try connect(to: socket)))
    }

    /// Keeps a shell's process to be ended afterwards, should its session not end it.
    ///
    /// - Parameter program: The name of the program that stands for the shell.
    func note(shell pid: pid_t, running program: String) {
        processes[pid] = program
    }

    /// Whether a process is there.
    nonisolated func isAlive(_ pid: pid_t) -> Bool {
        Self.isAlive(pid)
    }

    // MARK: Afterwards

    /// Kills what the test started and is still there, waits until it is gone, and
    /// removes the sockets.
    private func cleanUp() async {
        // A launch that is still under way is ended by the launcher's own way: the
        // session side is let go of, and the launcher then ends the session it was
        // starting. Letting go of one that was let go of already does nothing.
        for session in launched {
            session.session.close()
        }

        // Whatever still listens on a socket of this test's, which a launcher
        // started without saying which process it is.
        for socket in sockets {
            guard let descriptor = try? SessionSocket.connect(to: socket) else {
                continue
            }

            if let peer = SessionSocket.peer(of: descriptor) {
                processes[peer.pid] = Self.sessionProgram
            }

            close(descriptor)
        }

        await Self.kill(processes)

        for socket in sockets {
            unlink(socket)
        }
    }
}
