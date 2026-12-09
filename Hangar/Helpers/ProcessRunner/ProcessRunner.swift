//
//  ProcessRunner.swift
//  Hangar
//

import Foundation

/// Runs a program to its end and returns what it printed, and how it ended.
nonisolated enum ProcessRunner {
    /// What the program printed to standard output, whatever status it exited with.
    /// What it printed to standard error is dropped.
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
        try await result(of: executable, arguments: arguments, environment: environment, timeout: timeout).output
    }

    /// What the program exited with, and what it printed to standard output and to
    /// standard error.
    ///
    /// The program prints into files, not pipes. A pipe has to be read while the
    /// program runs, and that reading ends only when every process holding the pipe
    /// has let go of it, which a helper the program leaves behind may never do. With a
    /// file, the end of the program itself is the end, and a kill always brings it.
    /// A session program's `start` is such a program: it leaves a session behind, on purpose.
    ///
    /// The program is killed when it does not end in time, and when the task that waits
    /// for it is cancelled. Either way this returns only once the program has ended.
    ///
    /// - Parameters:
    ///   - executable: The full path of the program.
    ///   - environment: The variables the program is started with, in place of the app's.
    ///   - input: What the program reads on its standard input, from a file as well,
    ///     or `nil` for nothing to read.
    ///   - timeout: How long the program has to end.
    static func result(
        of executable: String,
        arguments: [String],
        environment: [String: String],
        input: Data? = nil,
        timeout: Duration
    ) async throws(ProcessRunError) -> ProcessRun {
        var reader: FileHandle?

        if let input {
            reader = try await inputFile(holding: input)
        }

        let printed = try KeptOutput()
        let complaints: KeptOutput

        do throws(ProcessRunError) {
            complaints = try KeptOutput()
        } catch {
            printed.discard()

            throw error
        }

        defer {
            printed.discard()
            complaints.discard()
        }

        let process = Process()
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        process.standardInput = reader ?? FileHandle.nullDevice
        process.standardOutput = printed.handle
        process.standardError = complaints.handle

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

        let output = try printed.read()
        let errors = try complaints.read()

        return ProcessRun(status: process.terminationStatus, output: output, errors: errors)
    }

    /// A file that holds `data`, opened for the program to read and already removed:
    /// the program reads the open file, and nothing is left behind whatever happens.
    /// It is written away from the main actor, as it may be many megabytes.
    @concurrent
    private static func inputFile(holding data: Data) async throws(ProcessRunError) -> FileHandle {
        let file = try KeptOutput(holding: data)

        defer {
            file.discard()
        }

        return try file.reader()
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
