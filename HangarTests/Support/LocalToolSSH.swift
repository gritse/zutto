//
//  LocalToolSSH.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Stands in for `ssh` by running the command it was to carry on this Mac: the
/// `hangar-session` that was built with the tests, with what follows the destination
/// in the argument list. So the launcher for sessions on other machines is tested whole,
/// against real sessions, and no test ever runs `ssh`.
///
/// ```
/// ssh … -- playground hangar-session start hangar-tests-8F3A…
///                     └─ <the tests' tool> start hangar-tests-8F3A…
/// ```
///
/// The sessions are asked for by name, as on another machine, and the program finds
/// them in a folder that only these tests use, which the variable names to it. A
/// session's shell is `/bin/cat`: the program is started with `SHELL` naming it, which
/// is what a session that chooses its shell goes by.
///
/// A test can have a command end as `ssh` or the machine's shell would end it, with a
/// status and a line on standard error, in place of running it.
///
/// Use it inside `SessionSandbox.run`, and tell the sandbox each session with
/// `note(_:in:)`, so that what a test started is ended afterwards.
@MainActor
final class LocalToolSSH: SSHRunning {
    /// How a command ends in place of being run.
    struct Scripted {
        let status: Int32
        var said = ""
    }

    /// The folder the sessions' sockets are in: short, because a session's name on
    /// another machine is longer than on this Mac, and a socket's path holds 103 bytes.
    static let folder = "/tmp/hangar-remote-tests-\(getuid())"

    /// Everything that was asked, in order.
    private(set) var calls: [FakeSSH.Call] = []

    /// The argument lists that were run to their end, in order.
    var runs: [[String]] {
        calls.compactMap { call in
            guard case .run(let arguments) = call else {
                return nil
            }

            return arguments
        }
    }

    /// How a command ends in place of being run, by its word: `true` for the one
    /// that makes the shared connection, `check` for the one that asks whether it is
    /// there, `exit` for the one that ends it, and `start`, `connect` and `end` for
    /// the session program's. Unless a test says otherwise, the connection is there
    /// once it was made: there is no real one here to ask.
    var scripted: [String: Scripted] = [:]

    /// Called with a command's word just before it is run to its end.
    var beforeRunning: (String) -> Void = { _ in }

    /// The programs that carry a connection, in the order they were started.
    private(set) var bridged: [SessionChild] = []

    /// The commands nobody waits for, each until it ended.
    private(set) var spawned: [Task<Void, Never>] = []

    private let tool: String

    private var environment: [String: String] {
        ToolRun.usualEnvironment.merging([SessionFolder.variable: Self.folder, "SHELL": "/bin/cat"]) { _, named in named }
    }

    /// - Parameter tool: Where `hangar-session` is: the sandbox's.
    init(tool: String) {
        self.tool = tool
    }

    /// The path of a session's socket as these tests have it.
    static func socket(of session: SessionID) -> String {
        SessionFolder.socket(named: session.remoteName, in: folder)
    }

    /// What `ssh` was to run on the machine: the words behind `--` and the
    /// destination. None for the command that ends the shared connection.
    static func command(in arguments: [String]) -> [String] {
        guard let separator = arguments.firstIndex(of: "--") else {
            return []
        }

        return Array(arguments.dropFirst(separator + 2))
    }

    /// The word a command is told apart by.
    private static func word(of arguments: [String]) -> String {
        let command = command(in: arguments)

        // What is asked of the shared connection itself: `exit`, or `check`.
        if let option = arguments.firstIndex(of: "-O"), arguments.indices.contains(option + 1) {
            return arguments[option + 1]
        }

        guard command.first == SSHCommandLine.tool else {
            return command.first ?? ""
        }

        return command.dropFirst().first ?? ""
    }

    func run(_ arguments: [String], timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        let word = Self.word(of: arguments)

        calls.append(.run(arguments))
        beforeRunning(word)

        if let scripted = scripted[word] {
            return ProcessRun(status: scripted.status, output: Data(), errors: Data(scripted.said.utf8))
        }

        // Making and ending the shared connection: there is none here.
        guard Self.command(in: arguments).first == SSHCommandLine.tool else {
            return ProcessRun(status: EXIT_SUCCESS, output: Data(), errors: Data())
        }

        return try await ProcessRunner.result(
            of: tool,
            arguments: Array(Self.command(in: arguments).dropFirst()),
            environment: environment,
            timeout: timeout
        )
    }

    /// Nothing the session program does reads an input through `ssh`.
    func run(_ arguments: [String], input: Data, timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.runReading(arguments, input: input))

        throw .failed(reason: "LocalToolSSH runs no command with an input")
    }

    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        calls.append(.bridge(arguments))

        let child: SessionChild

        if let scripted = scripted[Self.word(of: arguments)] {
            // A program that says its line and ends with the status, as `ssh` does
            // when it fails, or the machine's shell when it finds no program.
            let shell = SessionBridgeLauncher(executable: URL(fileURLWithPath: "/bin/sh"))

            child = try shell.start(["-c", "printf '%s\\n' \"$1\" >&2; exit \"$2\"", "sh", scripted.said, String(scripted.status)])
        } else {
            let program = SessionBridgeLauncher(executable: URL(fileURLWithPath: tool), environment: environment)

            child = try program.start(Array(Self.command(in: arguments).dropFirst()))
        }

        bridged.append(child)

        return child
    }

    func spawn(_ arguments: [String]) {
        calls.append(.spawn(arguments))

        guard Self.command(in: arguments).first == SSHCommandLine.tool, scripted[Self.word(of: arguments)] == nil else {
            return
        }

        let command = Array(Self.command(in: arguments).dropFirst())

        spawned.append(Task { [tool, environment] in
            _ = try? await ProcessRunner.result(of: tool, arguments: command, environment: environment, timeout: .seconds(20))
        })
    }

    /// Waits until every command nobody waits for has ended.
    func spawnedHaveEnded() async {
        for task in spawned {
            await task.value
        }
    }
}

extension SessionSandbox {
    /// Keeps a session that was started through `LocalToolSSH` to be ended
    /// afterwards, and its socket to be removed.
    func noteRemote(_ session: SessionID) {
        sockets.append(LocalToolSSH.socket(of: session))
    }
}
