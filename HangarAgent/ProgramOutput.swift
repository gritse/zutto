//
//  ProgramOutput.swift
//  Hangar Agent
//

import Darwin
import Foundation
import HangarRelay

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

        let reading = Task.detached {
            read(output, limit: limit)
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

        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?

        posix_spawn_file_actions_init(&actions)
        posix_spawnattr_init(&attributes)

        defer {
            posix_spawn_file_actions_destroy(&actions)
            posix_spawnattr_destroy(&attributes)
        }

        posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, ends[1], STDOUT_FILENO)
        posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0)

        var blocked = sigset_t()
        var atDefault = sigset_t()

        sigemptyset(&blocked)
        sigemptyset(&atDefault)

        for number in [SIGCHLD, SIGPIPE, SIGHUP, SIGTERM, SIGUSR1, SIGINT, SIGQUIT] {
            sigaddset(&atDefault, number)
        }

        let flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF

        posix_spawnattr_setflags(&attributes, Int16(flags))
        posix_spawnattr_setpgroup(&attributes, 0)
        posix_spawnattr_setsigmask(&attributes, &blocked)
        posix_spawnattr_setsigdefault(&attributes, &atDefault)

        let words: [UnsafeMutablePointer<CChar>?] = ([executable] + arguments).map { strdup($0) } + [nil]
        let variables: [UnsafeMutablePointer<CChar>?] = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]

        defer {
            for word in words + variables {
                free(word)
            }
        }

        var pid: pid_t = 0
        let code = posix_spawn(&pid, executable, &actions, &attributes, words, variables)

        close(ends[1])

        guard code == 0 else {
            close(ends[0])

            return nil
        }

        return (pid, ends[0])
    }

    /// Reads to the end, and closes the descriptor.
    ///
    /// - Returns: What was read, or `nil` past the limit.
    private static func read(_ descriptor: Int32, limit: Int) -> Data? {
        defer {
            close(descriptor)
        }

        var printed = Data()
        var buffer = [UInt8](repeating: 0, count: 64 << 10)

        while true {
            let count = Darwin.read(descriptor, &buffer, buffer.count)

            if count < 0, errno == EINTR {
                continue
            }

            guard count > 0 else {
                return printed
            }

            printed.append(contentsOf: buffer[..<count])

            guard printed.count <= limit else {
                return nil
            }
        }
    }
}
