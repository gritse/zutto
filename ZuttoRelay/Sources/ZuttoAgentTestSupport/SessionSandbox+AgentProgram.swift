//
//  SessionSandbox+AgentProgram.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// Zutto Agent's program in the sandbox, started in a mode: as a session's program, as
// the app starts it on this Mac.
//
// This is apart from the sandbox itself, which the session side's tests use where the
// agent is not built.

extension SessionProgram {
    /// The variable that says where Zutto Agent's program is, for tests that run
    /// where no build put it.
    static let agentVariable = "ZUTTO_AGENT_PROGRAM"

    /// Zutto Agent's program under test, as a session's program: where
    /// `ZUTTO_AGENT_PROGRAM` says, else the one inside the app the tests run in, else
    /// the one inside the app beside the tests' bundle, where Xcode builds both, else
    /// `Zutto Agent.app` there. An agent inside an app is preferred: what a test says
    /// of the agent's copies goes by where an app keeps it.
    nonisolated static var agentUnderTest: SessionProgram {
        DaemonProgram.session(executable: agentUnderTestPath)
    }

    private nonisolated static var agentUnderTestPath: String {
        if let named = ProcessInfo.processInfo.environment[agentVariable], !named.isEmpty {
            return named
        }

        let besideTheTests = Bundle(for: SessionSandbox.self).bundleURL.deletingLastPathComponent().path
        let bundles = [
            Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp,
            besideTheTests + "/Zutto.app/" + DaemonProgram.bundleInApp,
            besideTheTests + "/" + URL(fileURLWithPath: DaemonProgram.bundleInApp).lastPathComponent,
        ]
        let programs = bundles.map(DaemonProgram.executable(inBundle:))

        return programs.first { FileManager.default.isExecutableFile(atPath: $0) } ?? programs[0]
    }
}

extension SessionSandbox {
    /// Where Zutto Agent's program is: the one inside the app the tests run in.
    static var agentProgram: String {
        SessionProgram.agentUnderTest.executable
    }

    /// Runs Zutto Agent's program with these arguments, to its end.
    func runAgent(_ arguments: [String]) async throws -> ToolRun {
        try await ToolRun.result(of: Self.agentProgram, arguments: arguments)
    }

    /// Starts a session with `Zutto Agent session start`, on a new socket, and
    /// keeps it to be ended afterwards.
    func startWithAgent() async throws -> Started {
        let socket = newSocket()
        let run = try await runAgent([DaemonProgram.sessionWord, "start", socket])
        let printed = String(decoding: run.output, as: UTF8.self)

        #expect(run.status == EXIT_SUCCESS, "start said: \(String(decoding: run.errors, as: UTF8.self))")

        let pid = try #require(pid_t(printed.trimmingCharacters(in: .newlines)))

        note(session: pid)

        return Started(pid: pid, socket: socket)
    }
}
