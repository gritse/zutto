//
//  ToolSessionStarter.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay

/// Has a session started as the tests start one: the session program's `start`,
/// run by the test, and done once the session listens. The app starts none itself
/// (`NoSessionStarter`): this is the tests' own way to a session, without a daemon.
final class ToolSessionStarter: SessionStarting {
    private let program: SessionProgram?

    /// How long the program may take to start a session.
    static let startTimeout = Duration.seconds(10)

    /// - Parameter program: The session program, or `nil` for one that is not
    ///   there: every start fails then.
    init(program: SessionProgram?) {
        self.program = program
    }

    func start(socket: String) async throws(SessionLaunchError) {
        guard let program else {
            throw .missingExecutable
        }

        let run: ProcessRun

        do throws(ProcessRunError) {
            run = try await ProcessRunner.result(
                of: program.executable,
                arguments: program.words + ["start", socket],
                environment: ShellEnvironment.ofASessionProgram(from: ProcessInfo.processInfo.environment),
                timeout: Self.startTimeout
            )
        } catch {
            throw error == .timedOut ? .timedOut : .spawn(reason: error.message)
        }

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            throw .startFailed(status: run.status, message: said)
        }
    }
}
