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
/// process first ends whatever still listens in that folder.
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
    private var sockets: [String] = []

    private static let sessionProgram = "hangar-session"

    /// How long a process has to be gone once it was killed.
    private static let endTimeout = Duration.seconds(5)

    private init() throws {
        let program = try #require(Bundle.main.url(forAuxiliaryExecutable: Self.sessionProgram))

        tool = program.path
        launcher = SessionProcessLauncher(executable: program, sockets: Self.places, build: .tests)
    }

    /// Runs a test that starts sessions, and ends them afterwards.
    static func run(_ body: (SessionSandbox) async throws -> Void) async throws {
        await sweepOnce.value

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

    /// Has the sandbox's launcher start a session for a tab, as the app does, and
    /// keeps the session to be ended afterwards.
    func launch(for tab: WorkspaceTab.ID) -> LaunchedSession {
        let launched = launcher.launch(for: tab)

        note(launched.id)

        return launched
    }

    /// Keeps a session to be ended afterwards, and its socket to be removed. Its
    /// process is found then, through the socket.
    func note(_ session: SessionID) {
        sockets.append(Self.places.path(of: session))
    }

    /// The path of the socket of a session of the tests' own.
    func socket(of session: SessionID) -> String {
        Self.places.path(of: session)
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

        for (pid, program) in processes where Self.isRunning(pid, program: program) {
            kill(pid, SIGKILL)
        }

        let started = Array(processes.keys)

        await waitUntil(timeout: Self.endTimeout) {
            !started.contains(where: Self.isAlive)
        }

        for socket in sockets {
            unlink(socket)
        }
    }

    /// Ends what an earlier test process left in the tests' folder, once for each
    /// test process: every socket there is connected to, the session behind it
    /// killed, and the file removed.
    private static let sweepOnce = Task { @MainActor in
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        var left: [pid_t] = []

        for name in names {
            let socket = folder + "/" + name

            guard SocketByHand.isSocket(at: socket) else {
                continue
            }

            if let descriptor = try? SessionSocket.connect(to: socket) {
                if let peer = SessionSocket.peer(of: descriptor), isRunning(peer.pid, program: sessionProgram) {
                    kill(peer.pid, SIGKILL)
                    left.append(peer.pid)
                }

                close(descriptor)
            }

            unlink(socket)
        }

        await waitUntil(timeout: endTimeout) {
            !left.contains(where: isAlive)
        }
    }

    // MARK: Processes

    nonisolated static func isAlive(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    /// Whether the process of this id is there and runs the program of this name.
    nonisolated static func isRunning(_ pid: pid_t, program: String) -> Bool {
        guard isAlive(pid), let path = executablePath(of: pid) else {
            return false
        }

        return (path as NSString).lastPathComponent == program
    }

    /// The process's parent, or `nil` when the process is gone.
    nonisolated static func parent(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return pid_t(info.pbi_ppid)
    }

    private nonisolated static func executablePath(of pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))

        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else {
            return nil
        }

        return String(cString: path)
    }
}
