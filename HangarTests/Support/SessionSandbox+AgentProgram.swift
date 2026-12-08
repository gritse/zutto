//
//  SessionSandbox+AgentProgram.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

// Hangar Agent's program in the sandbox, started in a mode: as a session's program, as
// the app starts it on this Mac. It is the one inside the app that hosts the tests.
//
// This is apart from the sandbox itself, which the session side's tests use where the
// app is not built.

extension SessionProgram {
    /// Hangar Agent inside the app the tests run in, as a session's program.
    nonisolated static var agentInThisApp: SessionProgram {
        DaemonProgram.session(executable: DaemonProgram.executable(inBundle: Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp))
    }
}

extension SessionSandbox {
    /// Where Hangar Agent's program is: the one inside the app the tests run in.
    static var agentProgram: String {
        SessionProgram.agentInThisApp.executable
    }

    /// Runs Hangar Agent's program with these arguments, to its end.
    func runAgent(_ arguments: [String]) async throws -> ToolRun {
        try await ToolRun.result(of: Self.agentProgram, arguments: arguments)
    }

    /// Starts a session with `Hangar Agent session start`, on a new socket, and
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
