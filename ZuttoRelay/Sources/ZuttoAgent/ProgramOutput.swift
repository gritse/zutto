//
//  ProgramOutput.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Runs a short program and takes what it prints, as the agent asks `claude` for its
/// sessions (`ClaudeLookup`). Nothing of it outlives the question: it runs in a
/// process group of its own, which is killed, whatever it started, when it does not
/// end in time or the question is cancelled. With the signal for a child's end
/// ignored in the daemon (`SessionDaemon`), the system keeps nothing of it once it
/// ended, and nobody waits for it: its end is the end of what it prints.
///
/// It gets nothing of the agent's but its environment, as it is handed: no
/// descriptor beside its standard three, of which only its output is read. Its input
/// has nothing in it, or the line it is handed there, which no other user of the
/// machine can read, as they can its arguments.
nonisolated enum ProgramOutput {
    /// What became of a program that was run.
    enum Ran: Equatable, Sendable {
        /// The system did not start it.
        case notStarted

        /// It did not end in time, was cut short by a cancelled task, or printed more
        /// than the limit.
        case cutShort

        /// What it printed, once it closed its output. How it ended is not known: a
        /// program that crashed before it said anything printed nothing.
        case printed(Data)
    }

    /// The most that is read of what a program prints.
    static let usualLimit = 1 << 20

    /// What a program printed on its standard output, once it closed it, or `nil`
    /// when it could not be started, did not finish in time, or printed more than
    /// the limit: it is killed then, with its group.
    static func of(
        _ executable: String,
        arguments: [String],
        environment: [String: String],
        within time: Duration,
        limit: Int = usualLimit
    ) async -> Data? {
        let ran = await run(executable, arguments: arguments, environment: environment, line: nil, within: time, limit: limit)

        guard case .printed(let printed) = ran else {
            return nil
        }

        return printed
    }

    /// Runs a program and takes what it prints.
    ///
    /// - Parameter line: What the program is handed on its standard input, with the end
    ///   of a line behind it, or `nil` for an input with nothing in it. The input stays
    ///   open while the program runs, so the program reads a line and not to the end.
    static func run(
        _ executable: String,
        arguments: [String],
        environment: [String: String],
        line: Data?,
        within time: Duration,
        limit: Int = usualLimit
    ) async -> Ran {
        guard let (pid, output, input) = start(executable, arguments: arguments, environment: environment, takesInput: line != nil) else {
            return .notStarted
        }

        let reading = Task {
            await read(output, limit: limit, answering: input, with: line.map { $0 + Data("\n".utf8) } ?? Data())
        }

        let printed = await withTaskCancellationHandler {
            await TimeLimit.result(within: time) {
                await reading.value
            }
        } onCancel: {
            kill(-pid, SIGKILL)
        }

        // The reading ends once nothing holds the output open any more.
        kill(-pid, SIGKILL)

        // In a task of its own: one that was cancelled does not wait.
        await Task { await reap(pid) }.value

        guard let printed = printed ?? nil else {
            return .cutShort
        }

        return .printed(printed)
    }

    /// Waits for the program's end, a moment at most, where the signal for a child's
    /// end is not ignored, as in a test: the system keeps a child that ended until
    /// it is waited for. Where it is ignored, there is nothing to wait for.
    private static func reap(_ pid: pid_t) async {
        for _ in 0..<50 {
            guard waitpid(pid, nil, WNOHANG) == 0 else {
                return
            }

            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Starts the program in a group of its own, its output into a pipe, and its input
    /// from one when it is handed something.
    ///
    /// - Returns: Its process, the group's leader, the end to read its output from, and
    ///   the one to write its input to, if any.
    private static func start(
        _ executable: String,
        arguments: [String],
        environment: [String: String],
        takesInput: Bool
    ) -> (pid_t, output: Int32, input: Int32?)? {
        var output: [Int32] = [0, 0]
        var input: [Int32] = []

        guard pipe(&output) == 0 else {
            return nil
        }

        if takesInput {
            input = [0, 0]

            guard pipe(&input) == 0 else {
                output.forEach { _ = close($0) }

                return nil
            }

            // No program that is started meanwhile holds the end that is written to.
            DescriptorFlags.setCloseOnExec(input[1])
        }

        let pid = Platform.spawnForOutput(
            executable,
            arguments: arguments,
            environment: environment,
            input: input.first,
            output: output[1]
        )

        close(output[1])

        if let end = input.first {
            close(end)
        }

        guard let pid else {
            close(output[0])

            if let end = input.last {
                close(end)
            }

            return nil
        }

        return (pid, output[0], input.last)
    }

    /// Reads to the end, and closes the descriptor. It is read as a connection is,
    /// when the system says it can be (`DescriptorTransport`), so that no thread
    /// waits on it: a program that says nothing holds none of the few the tasks run
    /// on, which a short question's time limit needs. The transport reads no more
    /// than one byte past the limit, so that a program that prints without end
    /// leaves no more than that waiting while the tasks are too busy to take it.
    ///
    /// - Parameters:
    ///   - input: The program's input, which is written to and closed too, if any.
    ///   - bytes: What is written to it. A program that does not read it is read all
    ///     the same.
    /// - Returns: What was read, or `nil` past the limit.
    private static func read(_ descriptor: Int32, limit: Int, answering input: Int32?, with bytes: Data) async -> Data? {
        // Where nothing is sent, the null device stands for the other direction.
        let writing = input ?? open("/dev/null", O_WRONLY | O_CLOEXEC)

        guard writing >= 0 else {
            close(descriptor)

            return nil
        }

        let transport = DescriptorTransport(reading: descriptor, writing: writing, readLimit: limit + 1)

        transport.send(Array(bytes))

        defer {
            transport.close()
        }

        var printed = Data()

        for await bytes in transport.received {
            printed.append(contentsOf: bytes)

            guard printed.count <= limit else {
                return nil
            }
        }

        return printed
    }
}
