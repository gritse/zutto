//
//  HolderProcess.swift
//  Hangar
//

import Darwin

/// A process of this user that serves a socket as a session of a Hangar: a holder of
/// Hangar Agent's catalog (0.6), or a session of another copy or program. It is known
/// by its socket, which the catalog keeps, never by its process id; with the moment
/// it started, its id names this one process and no other that has the number later
/// (`ProcessBirth`).
///
/// Two are the same process when their id and start are: the path the system says
/// a program is at does not count.
public nonisolated struct HolderProcess: Hashable, Sendable {
    public let pid: pid_t

    /// The socket it was started to serve, as its command line has it.
    public let socket: String

    /// When it started, in microseconds since 1970.
    public let started: UInt64

    /// Its program's path, as the system has it.
    public let executable: String

    /// Whether it takes watchers (`WireFeature.watch`), as its command line says
    /// (`SessionCommand.watchableWord`): one that does not takes a connection as a
    /// window, and is not dialled.
    public let isWatchable: Bool

    public init(pid: pid_t, socket: String, started: UInt64, executable: String, isWatchable: Bool = false) {
        self.pid = pid
        self.socket = socket
        self.started = started
        self.executable = executable
        self.isWatchable = isWatchable
    }

    public static func == (one: HolderProcess, other: HolderProcess) -> Bool {
        one.pid == other.pid && one.started == other.started && one.socket == other.socket
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(pid)
        hasher.combine(started)
        hasher.combine(socket)
    }

    /// How long a holder that was told to end (SIGTERM) has before it is killed: as
    /// long as it gives its shell (`SessionTimes.shell`).
    public static let endTime = SessionTimes.usual.shell

    /// How long ago it started, at a moment in microseconds since 1970.
    public func age(at now: UInt64) -> Duration {
        .microseconds(now > started ? now - started : 0)
    }

    /// Whether the process that has its id now is still this one.
    public var runs: Bool {
        ProgramProcesses.started(pid) == started
    }

    /// Now, in microseconds since 1970, as a process's start is counted.
    public static func now() -> UInt64 {
        var time = timespec()

        clock_gettime(CLOCK_REALTIME, &time)

        return UInt64(time.tv_sec) * 1_000_000 + UInt64(time.tv_nsec / 1000)
    }
}

public nonisolated extension ProgramProcesses {
    /// The processes of this user, but this one, that serve a socket in a folder as a
    /// session of any Hangar: a program with "hangar" in its name, started with
    /// `serve <socket>` or `session serve <socket>` (`Hangar Agent`, the app's own
    /// program before it, `hangar-session`). Any other word, as `attach <socket>`,
    /// serves nothing. Only such programs' arguments are read, so that a look does
    /// not read every process's.
    ///
    /// - Parameter folder: The folder's path, without its last slash, as the
    ///   arguments have it.
    /// - Returns: `nil` when the system cannot say: the list of processes cannot be
    ///   read, or the arguments of a Hangar program that still runs.
    static func holders(inside folder: String) -> [HolderProcess]? {
        guard let pids = all() else {
            return nil
        }

        var holders: [HolderProcess] = []

        for pid in pids where pid != getpid() {
            // A process that is gone, or is another user's, is none of these.
            guard let birth = Platform.birth(of: pid), birth.uid == getuid(), let program = executable(of: pid) else {
                continue
            }

            guard program.split(separator: "/").last?.lowercased().contains("hangar") == true else {
                continue
            }

            // One that ended between the two questions, or ended and waits for its
            // parent, has none; one that runs on and does not say cannot be told.
            guard let arguments = arguments(of: pid) else {
                if !hasEnded(pid), Platform.birth(of: pid) == birth {
                    return nil
                }

                continue
            }

            if let socket = servedSocket(in: arguments), SessionSocket.folder(of: socket) == folder {
                holders.append(
                    HolderProcess(
                        pid: pid,
                        socket: socket,
                        started: birth.moment,
                        executable: program,
                        isWatchable: arguments.contains(SessionCommand.watchableWord)
                    )
                )
            }
        }

        return holders
    }

    /// When a process of this user started, in microseconds since 1970, or `nil`
    /// when there is none of this number, or it is another user's.
    static func started(_ pid: pid_t) -> UInt64? {
        guard let birth = Platform.birth(of: pid), birth.uid == getuid() else {
            return nil
        }

        return birth.moment
    }

    /// Whether a process is gone, or ended and is not waited for yet (a zombie).
    private static func hasEnded(_ pid: pid_t) -> Bool {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return true
        }

        return info.pbi_status == SZOMB
    }

    /// The socket a command line serves as a session: `<program> serve <socket> …`
    /// or `<program> session serve <socket> …`.
    internal static func servedSocket(in arguments: [String]) -> String? {
        let words = Array(arguments.dropFirst())

        if words.count > 1, words[0] == "serve" {
            return words[1]
        }

        if words.count > 2, words[0] == "session", words[1] == "serve" {
            return words[2]
        }

        return nil
    }
}
