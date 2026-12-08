//
//  HolderProcess.swift
//  Hangar
//

import Darwin

/// A process of this user that runs a program as a session, a holder of Hangar
/// Agent's catalog (0.6), with the socket it serves, which is what it is known by:
/// the catalog keeps no process ids. With the moment it started, its id names this
/// one process and no other that has the number later (`ProcessBirth`).
public nonisolated struct HolderProcess: Equatable, Hashable, Sendable {
    public let pid: pid_t

    /// The socket it was started to serve, as its command line has it.
    public let socket: String

    /// When it started, in microseconds since 1970.
    public let started: UInt64

    public init(pid: pid_t, socket: String, started: UInt64) {
        self.pid = pid
        self.socket = socket
        self.started = started
    }

    /// How long a holder that was told to end (SIGTERM) has before it is killed: as
    /// long as it gives its shell (`SessionTimes.shell`).
    public static let endTime = SessionTimes.usual.shell

    /// How long ago it started, at a moment in microseconds since 1970.
    public func age(at now: UInt64) -> Duration {
        .microseconds(now > started ? now - started : 0)
    }

    /// Now, in microseconds since 1970, as a process's start is counted.
    public static func now() -> UInt64 {
        var time = timespec()

        clock_gettime(CLOCK_REALTIME, &time)

        return UInt64(time.tv_sec) * 1_000_000 + UInt64(time.tv_nsec / 1000)
    }
}

public nonisolated extension ProgramProcesses {
    /// The processes of this user, but this one, that run a program as a session,
    /// each with its socket (`sessions(of:)`).
    static func holders(of program: SessionProgram) -> [HolderProcess] {
        let words = program.sessionWords

        return sessions(of: program).compactMap { pid in
            guard let arguments = arguments(of: pid), arguments.count > words.count + 1, let started = started(pid) else {
                return nil
            }

            return HolderProcess(pid: pid, socket: arguments[words.count + 1], started: started)
        }
    }

    /// When a process of this user started, in microseconds since 1970, or `nil`
    /// when there is none of this number, or it is another user's.
    static func started(_ pid: pid_t) -> UInt64? {
        guard let birth = Platform.birth(of: pid), birth.uid == getuid() else {
            return nil
        }

        return birth.moment
    }

    /// The paths inside a folder that a process of this user, of a program with
    /// "hangar" in its name, has among its arguments: the sockets that a session of
    /// any Hangar serves, whichever program and copy it runs (`Hangar Agent`, the
    /// app's own program before it, `hangar-session`). Only such processes are
    /// asked, so that a look does not read every process's arguments.
    ///
    /// - Parameter folder: The folder's path, without its last slash, as the
    ///   arguments have it.
    static func servedPaths(inside folder: String) -> Set<String> {
        var paths: Set<String> = []

        for pid in all() where pid != getpid() {
            guard let program = executable(of: pid), program.split(separator: "/").last?.lowercased().contains("hangar") == true else {
                continue
            }

            for argument in arguments(of: pid) ?? [] where SessionSocket.folder(of: argument) == folder {
                paths.insert(argument)
            }
        }

        return paths
    }
}
