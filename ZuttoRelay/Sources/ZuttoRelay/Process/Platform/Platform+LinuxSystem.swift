//
//  Platform+LinuxSystem.swift
//  Zutto
//

#if os(Linux)

import Foundation

// What `Platform` answers on Linux about a process and about where things are: what
// the system keeps of a process under `/proc`, the folder of the sessions that are
// asked for by name, and what keeps the system's cleaner from it.

nonisolated extension Platform {
    // MARK: A process

    /// Whose a process is and when it started, or `nil` when there is none of this
    /// number, or its record cannot be read now (`hasEnded(_:startedAt:)` tells the
    /// two apart).
    ///
    /// The system's record of a process (`/proc/<pid>/stat`) has its start, counted
    /// in clock ticks since the system started (`start(in:)`).
    static func birth(of pid: pid_t) -> ProcessBirth? {
        var status = stat()

        guard stat("/proc/\(pid)", &status) == 0, case .fields(let fields) = readRecord(of: pid), let start = start(in: fields) else {
            return nil
        }

        return ProcessBirth(uid: status.st_uid, moment: start)
    }

    // MARK: Files

    /// Writes what was written to a file to the disk, or says why not (`errno`).
    public static func flush(_ descriptor: Int32) -> Int32? {
        fsync(descriptor) == 0 ? nil : errno
    }

    /// When the file a status is of last changed, in microseconds since 1970.
    public static func modified(_ status: stat) -> UInt64 {
        UInt64(max(status.st_mtim.tv_sec, 0)) * 1_000_000 + UInt64(max(status.st_mtim.tv_nsec, 0) / 1000)
    }

    // MARK: Shells

    /// The bash that comes with the system, when it is too old for the shell
    /// integration (`IntegratedShell`): none on Linux, where the script itself looks
    /// at the version of the bash that reads it.
    static let outdatedBash: String? = nil

    // MARK: Certificates

    /// The files in which the certificates of the authorities can be, by which a server
    /// is known: those Foundation looks at (`EasyHandle.swift`, `setCARootBundlePath`, at
    /// `swift-6.4.4-RELEASE`), in its order. A machine that has none of them knows no
    /// server, and what fails then says the same as for a certificate that is not good.
    public static let certificateFiles: [String]? = [
        "/etc/ssl/certs/ca-certificates.crt",
        "/etc/pki/tls/certs/ca-bundle.crt",
        "/usr/share/ssl/certs/ca-bundle.crt",
        "/usr/local/share/certs/ca-root-nss.crt",
        "/etc/ssl/cert.pem",
    ]

    // MARK: The agent

    /// Whether `zutto-session` is the agent of this system, which `daemon` and
    /// `connect` alone start and reach in its own places (`LinuxAgentPlaces`): on
    /// Linux it is.
    public static let toolIsTheAgent = true

    /// The machine's id, as the system keeps it for programs that need one that
    /// stays (`machine-id(5)`), or D-Bus's copy of it, or `nil` where it has none, as
    /// a container may not.
    public static var machineID: String? {
        for file in ["/etc/machine-id", "/var/lib/dbus/machine-id"] {
            guard let data = FileManager.default.contents(atPath: file) else {
                continue
            }

            let id = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            if !id.isEmpty {
                return id
            }
        }

        return nil
    }

    /// The host's name as the system has it, never looked up on a network, or `nil`
    /// when it cannot be read.
    public static var hostName: String? {
        var name = [CChar](repeating: 0, count: 256)

        guard gethostname(&name, name.count - 1) == 0 else {
            return nil
        }

        return String(cString: name)
    }

    // MARK: Where things are

    /// Where the sockets of sessions that are asked for by name are: one folder for
    /// each user under `/tmp`, as tmux has it. It is the same whatever the login
    /// looks like, so the `start` of one login and the `connect` of another agree,
    /// which a folder that depends on the login's environment would not promise.
    ///
    /// Anybody can make a folder of this name first. A session refuses a folder
    /// that is not its user's alone (`SessionListener`), and `connect` refuses a
    /// session of another user.
    static var sessionFolder: String {
        "/tmp/zutto-\(getuid())"
    }

    /// Whether the system's cleaner of temporary files takes a session's socket
    /// unless it is kept away. On Linux it does.
    static let cleanersTakeSockets = true

    /// Keeps the system's cleaner of temporary files away from a folder for as long
    /// as the descriptor this returns is open.
    ///
    /// `systemd-tmpfiles` removes what was not touched for ten days from `/tmp`, a
    /// session's socket among it: a socket's times do not change when it is
    /// connected to. It leaves a folder alone, with everything in it, while
    /// somebody holds a lock on it (`tmpfiles.d(5)`). A session holds a shared one.
    ///
    /// - Returns: The descriptor that holds the lock, closed when a program is
    ///   started, or `nil` when the folder could not be opened or locked.
    static func holdAgainstCleaners(_ folder: String) -> Int32? {
        let descriptor = open(folder, O_RDONLY | O_DIRECTORY | O_CLOEXEC)

        guard descriptor >= 0 else {
            return nil
        }

        guard flock(descriptor, LOCK_SH | LOCK_NB) == 0 else {
            close(descriptor)

            return nil
        }

        return descriptor
    }
}

#endif
