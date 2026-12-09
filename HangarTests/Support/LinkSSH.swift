//
//  LinkSSH.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Stands in for `ssh` to a Mac by running, on this Mac, what `ssh` was to run there
/// behind the destination, as the Mac's shell would: the words go to `/bin/sh -c`
/// with `HOME` set to a folder of the test's, in which the test made the agent's link
/// where Hangar looks for it (`Library/Application Support/Hangar.tests/bin`). So the
/// quoting of the link's path and of a socket is the real one. `connect` is told the
/// test's daemon by its socket and catalog, which no other Hangar reaches.
///
/// ```
/// ssh … -- work-mac "$HOME/Library/Application Support/Hangar.tests/bin/hangar-session" connect
///                   └─ /bin/sh -c '"$HOME/…/hangar-session" connect --socket <agent> --catalog <folder>'
/// ```
///
/// What makes or asks about the shared connection succeeds: there is none here. A
/// test can have a command end with a status, a line on standard output and one on
/// standard error, by its word, in place of running it.
@MainActor
final class LinkSSH: SSHRunning {
    /// How a command ends in place of being run.
    struct Scripted {
        let status: Int32
        var printed = ""
        var said = ""
    }

    private(set) var calls: [FakeSSH.Call] = []

    var scripted: [String: Scripted] = [:]

    /// The home folder the Mac's shell has.
    let home: String

    private let agentSocket: String
    private let catalog: String

    init(home: String, agentSocket: String, catalog: String) {
        self.home = home
        self.agentSocket = agentSocket
        self.catalog = catalog
    }

    /// Makes the agent's link of the tests' build in a home folder, to a program.
    static func link(inHome home: String, to program: String) throws {
        let folder = home + "/Library/Application Support/" + SessionBuild.tests.supportFolder

        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try StableLink.point(folder + "/bin/" + DaemonProgram.linkName, at: program)
    }

    /// The words `ssh` was to run on the Mac, behind the destination.
    private static func command(in arguments: [String]) -> [String] {
        guard let separator = arguments.firstIndex(of: "--") else {
            return []
        }

        return Array(arguments.dropFirst(separator + 2))
    }

    func run(_ arguments: [String], timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.run(arguments))

        return ProcessRun(status: EXIT_SUCCESS, output: Data(), errors: Data())
    }

    /// Runs the words `ssh` was to run on the Mac with the Mac's shell, here, on
    /// `input`, in `stagingEnvironment`, as a command `ssh` hands the Mac's shell.
    func run(_ arguments: [String], input: Data, timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        calls.append(.runReading(arguments, input: input))

        let environment = ToolRun.usualEnvironment.merging(stagingEnvironment) { _, named in named }

        return try await ProcessRunner.result(
            of: "/bin/sh",
            arguments: ["-c", Self.command(in: arguments).joined(separator: " ")],
            environment: environment,
            input: input,
            timeout: timeout
        )
    }

    /// The Mac's temporary folder, as its shell has it in `TMPDIR`.
    var temporary: String {
        home + "/tmp"
    }

    /// What the shell of a command with an input has beside `PATH` and `LANG`: the
    /// home folder and `TMPDIR` unless a test says otherwise.
    lazy var stagingEnvironment = ["HOME": home, "TMPDIR": temporary]

    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        calls.append(.bridge(arguments))

        let command = Self.command(in: arguments)
        let word = command.dropFirst().first ?? ""
        let shell = SessionBridgeLauncher(executable: URL(fileURLWithPath: "/bin/sh"), environment: ToolRun.usualEnvironment.merging(["HOME": home]) { _, named in named })

        if let scripted = scripted[word] {
            let script = #"[ -n "$1" ] && printf '%s\n' "$1"; printf '%s\n' "$2" >&2; exit "$3""#

            return try shell.start(["-c", script, "sh", scripted.printed, scripted.said, String(scripted.status)])
        }

        let options = word == DaemonProgram.connectWord ? [DaemonProgram.socketOption, agentSocket.shellQuoted, DaemonProgram.catalogOption, catalog.shellQuoted] : []

        return try shell.start(["-c", (command + options).joined(separator: " ")])
    }

    func spawn(_ arguments: [String]) {
        calls.append(.spawn(arguments))
    }
}
