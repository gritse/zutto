//
//  SessionStarter+Spawning.swift
//  Zutto
//

import Foundation

// Starting the session's process, cut loose from this one: the pipe it says that it
// listens on, and what its start is asked for.

extension SessionStarter {
    /// The lowest number an end of the pipe gets.
    private static let lowestPipeEnd: Int32 = 3

    /// A pipe whose ends are closed when a program is started, and are not among the
    /// standard three.
    ///
    /// Whoever starts this program may have closed one of those, as `start >&-`
    /// does, and the system then hands out its number for an end of the pipe. The
    /// session is given the null device on each of the three, which would take the
    /// place of that end, and the session's process id is printed to descriptor 1,
    /// which would go into the pipe. So both ends are moved up.
    ///
    /// - Returns: `nil` when no pipe could be made, with the system's `errno`.
    static func pipeAboveTheStandardThree() -> (reading: Int32, writing: Int32)? {
        var ends: [Int32] = [-1, -1]

        guard pipe(&ends) == 0 else {
            return nil
        }

        let reading = fcntl(ends[0], F_DUPFD_CLOEXEC, lowestPipeEnd)
        let writing = fcntl(ends[1], F_DUPFD_CLOEXEC, lowestPipeEnd)
        let code = errno

        close(ends[0])
        close(ends[1])

        guard reading >= 0, writing >= 0 else {
            if reading >= 0 {
                close(reading)
            }

            if writing >= 0 {
                close(writing)
            }

            errno = code

            return nil
        }

        return (reading, writing)
    }

    /// How starting the program went: its process id, with whether it was started
    /// disclaimed, or the system's error.
    enum Spawned {
        case success(pid_t, disclaimed: Bool)
        case failure(Int32)

        var code: Int32 {
            switch self {
            case .success: 0
            case .failure(let code): code
            }
        }
    }

    /// The signals the session gets back as a new program has them, whatever this
    /// program inherited. The hangup is not among them: it stays ignored.
    private static let signalsAtDefault = [SIGINT, SIGQUIT, SIGTERM, SIGPIPE, SIGCHLD, SIGUSR1]

    /// Starts the program as a session of its own that inherits nothing but the
    /// descriptor it says `ready` on. How a program is kept from inheriting what
    /// this one holds differs between systems (`Platform`).
    ///
    /// - Parameter disclaimed: Whether it is started as the process that answers for
    ///   itself to macOS's privacy.
    ///
    /// A program whose file the system refuses to start, as `/proc/self/exe` where it
    /// cannot be run, is started from its first word's path, when that is another
    /// (`SessionProgram.executables`).
    static func spawn(_ program: SessionProgram, serving socket: String, saying ready: Int32, disclaimed: Bool, shell: HolderShell?) -> Spawned {
        let arguments = program.serveCommandLine(socket: socket, ready: ready, shell: shell)
        var spawned = Spawned.failure(ENOENT)

        for executable in program.executables {
            spawned = Platform.spawnSession(
                executable,
                arguments: arguments,
                keeping: ready,
                signalsAtDefault: signalsAtDefault,
                disclaimed: disclaimed
            )

            if case .success = spawned {
                break
            }
        }

        return spawned
    }
}
