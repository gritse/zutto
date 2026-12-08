//
//  LinkSSH.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Stands in for `ssh` to a Mac by running, on this Mac, the agent's program through
/// a stable link a test made, with what `ssh` was to run behind the destination: the
/// agent's link in Application Support becomes the test's link, `connect` reaches
/// the test's daemon by its socket and catalog, and `attach` takes the socket as the
/// Mac's shell would read it, out of its quotes. So the connection to another Mac's
/// agent and the attaching of its tabs are tested whole, and no test runs `ssh`.
///
/// ```
/// ssh … -- work-mac "$HOME/Library/Application Support/Hangar.tests/bin/hangar-session" connect
///                   └─ <the test's link> connect --socket <agent> --catalog <folder>
/// ```
///
/// What makes or asks about the shared connection succeeds: there is none here. A
/// test can have a command end with a status and a line on standard error, by its
/// word, in place of running it, as `LocalToolSSH` does.
@MainActor
final class LinkSSH: SSHRunning {
    private(set) var calls: [FakeSSH.Call] = []

    var scripted: [String: LocalToolSSH.Scripted] = [:]

    private let link: String
    private let agentSocket: String
    private let catalog: String

    init(link: String, agentSocket: String, catalog: String) {
        self.link = link
        self.agentSocket = agentSocket
        self.catalog = catalog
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

    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        calls.append(.bridge(arguments))

        let command = Self.command(in: arguments)
        let word = command.dropFirst().first ?? ""

        if let scripted = scripted[word] {
            let shell = SessionBridgeLauncher(executable: URL(fileURLWithPath: "/bin/sh"))

            return try shell.start(["-c", "printf '%s\\n' \"$1\" >&2; exit \"$2\"", "sh", scripted.said, String(scripted.status)])
        }

        let words: [String]

        switch word {
        case DaemonProgram.connectWord:
            words = [word, DaemonProgram.socketOption, agentSocket, DaemonProgram.catalogOption, catalog]

        case DaemonProgram.attachWord:
            // The Mac's shell takes the quotes away.
            words = [word, String((command.last ?? "").dropFirst().dropLast())]

        default:
            words = Array(command.dropFirst())
        }

        let program = SessionBridgeLauncher(executable: URL(fileURLWithPath: link), environment: ToolRun.usualEnvironment)

        return try program.start(words)
    }

    func spawn(_ arguments: [String]) {
        calls.append(.spawn(arguments))
    }
}
