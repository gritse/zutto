//
//  SessionSandbox+AppProgram.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

// The app's own program in the sandbox, started in a mode: as a session's program, as
// the app starts it on this Mac. The app that hosts the tests is that program, so a
// test runs a second copy of what it runs in.
//
// This is apart from the sandbox itself, which the session side's tests use where the
// app is not built.

extension SessionSandbox {
    /// Where the app's program is: the one the tests run in.
    static var appProgram: String {
        get throws {
            try #require(Bundle.main.executablePath, "the app that hosts the tests does not know where its program is")
        }
    }

    /// Runs the app's program with these arguments, to its end.
    func runApp(_ arguments: [String]) async throws -> ToolRun {
        try await ToolRun.result(of: try Self.appProgram, arguments: arguments)
    }

    /// Starts a session with `Hangar session start`, on a new socket, and keeps it
    /// to be ended afterwards.
    func startWithApp() async throws -> Started {
        let socket = newSocket()
        let run = try await runApp([ProgramMode.sessionWord, "start", socket])
        let printed = String(decoding: run.output, as: UTF8.self)

        #expect(run.status == EXIT_SUCCESS, "start said: \(String(decoding: run.errors, as: UTF8.self))")

        let pid = try #require(pid_t(printed.trimmingCharacters(in: .newlines)))

        note(session: pid)

        return Started(pid: pid, socket: socket)
    }
}
