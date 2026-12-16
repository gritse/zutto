//
//  SessionSandbox.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay

/// Where a test starts real sessions, with the `zutto-session` that was built with the
/// tests, or with Zutto Agent's program, and what ends them afterwards.
///
/// A session is nobody's child and outlives whoever started it: the test, and the
/// test process too. So every test that starts one runs inside `run`, which keeps the
/// process id of each session and each shell the test had, and when the test is done,
/// also when it failed or threw, kills what is still there and removes the sockets.
///
/// The sockets are in a folder that only tests use (`SystemByHand.testsFolder`). A
/// test process that crashed could not clean up after itself, so the first sandbox of
/// each test process first ends what listens in that folder on a socket that is a few
/// minutes old: older than any test runs, so that test processes that run side by
/// side leave each other's sessions alone (`SessionSandbox+Processes.swift`).
///
/// Nothing here is the app's: the session side's tests build without it. What starts
/// sessions as the app does is in `SessionSandbox+Launching.swift`, beside the app's
/// own test helpers.
@MainActor
final class SessionSandbox {
    /// A session a test started.
    struct Started {
        let pid: pid_t
        let socket: String
    }

    /// The folder the tests' sockets are in.
    static let folder = SystemByHand.testsFolder

    /// The variable that says where `zutto-session` is, for tests that run where
    /// no build put it: the Linux build's, and `swift test` on a Mac.
    static let toolVariable = "ZUTTO_SESSION_TOOL"

    /// Where `zutto-session` is (`toolPath`).
    let tool: String

    /// The processes to end afterwards, each with the programs one of which it has
    /// to be running to be ended: a number can be another process's by then.
    private var processes: [pid_t: Set<String>] = [:]

    /// The sockets to remove afterwards.
    var sockets: [String] = []

    /// What is done first afterwards, before anything is killed: whoever started
    /// something in a way of its own lets go of it here.
    var afterwards: [() -> Void] = []

    /// The tool's name.
    static let sessionProgram = SessionProgram.toolName

    /// The names of the programs a session can be: the tool, Zutto Agent's program,
    /// which is a session when it is asked with `session`, and the app's own, which
    /// once was. What listens on a socket of the tests' is ended when it runs one of
    /// these, and is never this process, whose program in the app's tests has the
    /// app's name too.
    static let sessionPrograms: Set = [sessionProgram, "Zutto Agent", "Zutto"]

    private init() throws {
        tool = try Self.toolPath()
    }

    /// Where `zutto-session` is: where the variable says, or where Xcode builds
    /// its `zutto-session` target, which is the folder the app is built into and
    /// the tests' bundle of the session side too. So it is looked for beside the
    /// app the tests run in (the app's tests), and beside the tests' bundle (the
    /// session side's tests, which run in no app). It is not inside the app: a
    /// session on a Mac is Zutto Agent's program.
    static func toolPath() throws -> String {
        if let named = ProcessInfo.processInfo.environment[toolVariable], !named.isEmpty {
            return named
        }

        let folders = [
            Bundle.main.bundleURL.deletingLastPathComponent(),
            Bundle(for: SessionSandbox.self).bundleURL.deletingLastPathComponent(),
        ]

        let built = folders
            .map { $0.appendingPathComponent(sessionProgram).path }
            .first { FileManager.default.isExecutableFile(atPath: $0) }

        return try #require(
            built,
            "zutto-session is neither beside the app nor beside the tests' bundle: \(toolVariable) has to say where it is"
        )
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

    /// Runs `zutto-session` with these arguments, to its end.
    ///
    /// - Parameter environment: Variables it is started with, beside the usual few.
    func runTool(_ arguments: [String], environment: [String: String] = [:]) async throws -> ToolRun {
        try await ToolRun.result(of: tool, arguments: arguments, environment: environment)
    }

    /// Starts a session with `zutto-session start`, on a new socket, or on the one
    /// at a path.
    func start(on socket: String? = nil) async throws -> Started {
        let socket = socket ?? newSocket()

        return try started(by: try await runTool(["start", socket]), on: socket)
    }

    /// Starts a session that is asked for by a name, in a folder that the variable
    /// names to the program. Its socket is removed afterwards, and the folder is
    /// the test's to remove.
    func start(named name: String, in folder: String) async throws -> Started {
        let socket = SessionFolder.socket(named: name, in: folder)

        sockets.append(socket)

        return try started(by: try await runTool(["start", name], environment: [SessionFolder.variable: folder]), on: socket)
    }

    /// What `start` printed, read as the session it started.
    private func started(by run: ToolRun, on socket: String) throws -> Started {
        let printed = String(decoding: run.output, as: UTF8.self)

        #expect(run.status == EXIT_SUCCESS, "start said: \(String(decoding: run.errors, as: UTF8.self))")
        #expect(printed.hasSuffix("\n"))

        let pid = try #require(pid_t(printed.trimmingCharacters(in: .newlines)))

        processes[pid] = Self.sessionPrograms

        return Started(pid: pid, socket: socket)
    }

    /// Connects to a session's socket by hand, and keeps the process at its other
    /// end to be ended afterwards.
    ///
    /// - Returns: The connection's descriptor, which is the test's.
    func connect(to socket: String) throws -> Int32 {
        let descriptor = try SessionSocket.connect(to: socket)

        if let peer = SessionSocket.peer(of: descriptor) {
            processes[peer.pid] = Self.sessionPrograms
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
        processes[pid] = [program]
    }

    /// Keeps a session's process to be ended afterwards, when the test started it
    /// in a way of its own.
    func note(session pid: pid_t) {
        processes[pid] = Self.sessionPrograms
    }

    /// Whether a process is there.
    nonisolated func isAlive(_ pid: pid_t) -> Bool {
        Self.isAlive(pid)
    }

    // MARK: Afterwards

    /// Kills what the test started and is still there, waits until it is gone, and
    /// removes the sockets.
    private func cleanUp() async {
        for letGo in afterwards {
            letGo()
        }

        // Whatever still listens on a socket of this test's, which a launcher
        // started without saying which process it is.
        for socket in sockets {
            guard let descriptor = try? SessionSocket.connect(to: socket) else {
                continue
            }

            if let peer = SessionSocket.peer(of: descriptor) {
                processes[peer.pid] = Self.sessionPrograms
            }

            close(descriptor)
        }

        await Self.kill(processes)

        for socket in sockets {
            unlink(socket)
        }
    }
}
