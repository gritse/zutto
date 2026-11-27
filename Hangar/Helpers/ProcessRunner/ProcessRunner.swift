//
//  ProcessRunner.swift
//  Hangar
//

import Foundation

/// Runs a program to its end and returns what it printed.
nonisolated enum ProcessRunner {
    /// What the program printed, whatever status it exited with.
    ///
    /// The program prints into a file, not a pipe. A pipe has to be read while the
    /// program runs, and that reading ends only when every process holding the pipe
    /// has let go of it, which a helper the program leaves behind may never do. With a
    /// file, the end of the program itself is the end, and a kill always brings it.
    ///
    /// The program is killed when it does not end in time, and when the task that waits
    /// for it is cancelled. Either way this returns only once the program has ended.
    ///
    /// - Parameters:
    ///   - executable: The full path of the program.
    ///   - environment: The variables the program is started with, in place of the app's.
    ///   - timeout: How long the program has to end.
    static func output(
        of executable: String,
        arguments: [String],
        environment: [String: String],
        timeout: Duration
    ) async throws(ProcessRunError) -> Data {
        let file = FileManager.default.temporaryDirectory.appending(path: "hangar-output-\(UUID().uuidString)")
        let onlyThePerson: [FileAttributeKey: Any] = [.posixPermissions: 0o600]

        guard
            FileManager.default.createFile(atPath: file.path, contents: nil, attributes: onlyThePerson),
            let output = try? FileHandle(forWritingTo: file)
        else {
            throw .failed(reason: "There was nowhere to keep what it prints.")
        }

        defer {
            try? output.close()
            try? FileManager.default.removeItem(at: file)
        }

        let process = Process()
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        process.terminationHandler = { _ in
            exited.finish()
        }

        do {
            try process.run()
        } catch {
            throw .failed(reason: error.localizedDescription)
        }

        let pid = process.processIdentifier

        // A program that does not end is killed, which no program can ignore. The task
        // tells afterwards whether it came to that.
        let deadline = Task {
            do {
                try await Task.sleep(for: timeout)
            } catch {
                return false
            }

            kill(pid, SIGKILL)

            return true
        }

        // The end is waited for in a task of its own, which goes on when this one is
        // cancelled. A wait in this task would end at once then, with the program still
        // running: nothing could be asked about how it ended, and nothing would end it.
        // Cancelling kills the program instead, and its end is the end of the wait.
        await withTaskCancellationHandler {
            await Task {
                for await _ in exits {}
            }.value
        } onCancel: {
            kill(pid, SIGKILL)
        }

        deadline.cancel()

        guard process.terminationReason == .exit else {
            throw await reasonItWasEnded(by: process.terminationStatus, deadline: deadline)
        }

        do {
            return try Data(contentsOf: file)
        } catch {
            throw .failed(reason: error.localizedDescription)
        }
    }

    /// Why a program ended by a signal: this task was cancelled, the program ran out of
    /// time, or the signal came from elsewhere, as it does when the program crashes.
    private static func reasonItWasEnded(by signal: Int32, deadline: Task<Bool, Never>) async -> ProcessRunError {
        guard !Task.isCancelled else {
            return .cancelled
        }

        guard await !deadline.value else {
            return .timedOut
        }

        return .failed(reason: "It was ended by signal \(signal).")
    }
}
