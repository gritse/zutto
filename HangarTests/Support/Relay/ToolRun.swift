//
//  ToolRun.swift
//  HangarTests
//

import Foundation

/// How `hangar-session` did when a test ran it to its end: what it exited with, and
/// what it printed.
///
/// The program prints into files, not pipes: `start` leaves a session behind, and
/// reading a pipe ends only when everything that holds it has let go. It is started
/// with a few variables of the test's choosing and next to nothing of the test
/// process's environment, so that what it does never depends on who runs the tests.
nonisolated struct ToolRun: Sendable {
    /// The status the program exited with.
    let status: Int32

    /// What it printed to standard output.
    let output: Data

    /// What it printed to standard error.
    let errors: Data

    /// What a program is started with when the test names nothing else. Of the
    /// test process's own environment it gets one thing: where a program built to
    /// count what it ran writes its counts, as Xcode builds it for tests. Without
    /// that it says on standard error that it found nowhere to write them.
    static let usualEnvironment: [String: String] = {
        var environment = ["PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8"]

        environment[profileVariable] = ProcessInfo.processInfo.environment[profileVariable]

        return environment
    }()

    private static let profileVariable = "LLVM_PROFILE_FILE"

    /// Runs a program to its end. It is killed when it does not end in time, with
    /// the one signal that cannot be blocked: on Linux a program started with
    /// `Process` has the signals blocked that the thread it was started from has.
    ///
    /// - Parameters:
    ///   - tool: The full path of the program.
    ///   - environment: The variables it is started with, beside the usual ones.
    static func result(
        of tool: String,
        arguments: [String],
        environment: [String: String] = [:],
        timeout: Duration = .seconds(30)
    ) async throws -> ToolRun {
        let folder = try TemporaryFolder()
        let printed = folder.url.appending(path: "output")
        let complaints = folder.url.appending(path: "errors")

        for file in [printed, complaints] {
            _ = FileManager.default.createFile(atPath: file.path, contents: nil)
        }

        let program = Process()
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)
        let output = try FileHandle(forWritingTo: printed)
        let errors = try FileHandle(forWritingTo: complaints)

        defer {
            try? output.close()
            try? errors.close()
        }

        program.executableURL = URL(fileURLWithPath: tool)
        program.arguments = arguments
        program.environment = usualEnvironment.merging(environment) { _, named in named }
        program.standardInput = FileHandle.nullDevice
        program.standardOutput = output
        program.standardError = errors

        program.terminationHandler = { _ in
            exited.finish()
        }

        try program.run()

        let pid = program.processIdentifier

        let deadline = Task {
            do {
                try await Task.sleep(for: timeout)
            } catch {
                return
            }

            SystemByHand.kill(pid, SIGKILL)
        }

        for await _ in exits {}

        deadline.cancel()

        return ToolRun(
            status: program.terminationStatus,
            output: try Data(contentsOf: printed),
            errors: try Data(contentsOf: complaints)
        )
    }
}
