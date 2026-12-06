//
//  ProgramSessionStarter.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Has a session started by running a session program's `start`, as a child of the
/// app that exits once the session listens.
///
/// ```
/// app ── Process ──► Hangar session start <socket> ──► Hangar session serve (stays)
///                          exits 0
/// ```
///
/// This is how the app starts a session itself, when its daemon cannot be used: the
/// program is then the app's own (`SessionProgram.thisApp`). Such a session belongs
/// to the app for macOS, unlike one the daemon starts: Force Quit ends it with the
/// app, and so does the Background App Activity switch
/// (`docs/server-research.md`, section 12.7). The tests start `hangar-session` this
/// way.
final class ProgramSessionStarter: SessionStarting {
    /// The program whose `start` is run, or `nil` when the app does not know where
    /// its own program is.
    private let program: SessionProgram?

    /// How long `start` has to end. It takes a tenth of a second, and gives up by
    /// itself after five.
    static let startTimeout = Duration.seconds(10)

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
