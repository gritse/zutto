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
/// descriptor beside its standard three, of which only its output is read.
nonisolated enum ProgramOutput {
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
        guard let (pid, output) = start(executable, arguments: arguments, environment: environment) else {
            return nil
        }

        let reading = Task {
            await read(output, limit: limit)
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
        await reap(pid)

        return printed ?? nil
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

    /// Starts the program in a group of its own, its output into a pipe.
    ///
    /// - Returns: Its process, the group's leader, and the pipe's end to read.
    private static func start(_ executable: String, arguments: [String], environment: [String: String]) -> (pid_t, Int32)? {
        var ends: [Int32] = [0, 0]

        guard pipe(&ends) == 0 else {
            return nil
        }

        let pid = Platform.spawnForOutput(executable, arguments: arguments, environment: environment, output: ends[1])

        close(ends[1])

        guard let pid else {
            close(ends[0])

            return nil
        }

        return (pid, ends[0])
    }

    /// Reads to the end, and closes the descriptor. It is read as a connection is,
    /// when the system says it can be (`DescriptorTransport`), so that no thread
    /// waits on it: a program that says nothing holds none of the few the tasks run
    /// on, which a short question's time limit needs. The transport reads no more
    /// than one byte past the limit, so that a program that prints without end
    /// leaves no more than that waiting while the tasks are too busy to take it.
    ///
    /// - Returns: What was read, or `nil` past the limit.
    private static func read(_ descriptor: Int32, limit: Int) async -> Data? {
        // Nothing is ever sent: the null device stands for the other direction.
        let nowhere = open("/dev/null", O_WRONLY | O_CLOEXEC)

        guard nowhere >= 0 else {
            close(descriptor)

            return nil
        }

        let transport = DescriptorTransport(reading: descriptor, writing: nowhere, readLimit: limit + 1)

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
