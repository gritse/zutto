//
//  Platform+DarwinSystem.swift
//  Zutto
//

#if canImport(Darwin)

import Darwin
import Foundation

// What `Platform` answers on macOS about a process and about where things are.

nonisolated extension Platform {
    // MARK: A process

    /// Whose a process is and when it started, or `nil` when there is none of this
    /// number, or it is not this user's to ask about.
    static func birth(of pid: pid_t) -> ProcessBirth? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)

        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return nil
        }

        return ProcessBirth(uid: info.pbi_uid, moment: info.pbi_start_tvsec * microsecondsPerSecond + info.pbi_start_tvusec)
    }

    private static let microsecondsPerSecond: UInt64 = 1_000_000

    // MARK: This program

    /// Where this program's file is, or `nil` when the system does not say.
    public static var thisProgram: String? {
        Bundle.main.executablePath
    }

    /// What a second process of this program is started from: its file.
    public static var programToStart: String? {
        Bundle.main.executablePath
    }

    /// Gives this process a name the system shows for it: nothing to do on macOS,
    /// where a second process of this program is started from its own file
    /// (`programToStart`), whose name the system shows.
    public static func nameThisProcess(_ name: String) {}

    // MARK: Files

    /// Writes what was written to a file to the disk, or says why not (`errno`).
    /// A drive may keep what `fsync` flushed in its cache; the full flush asks it to
    /// write it, and a file system that cannot is flushed as it can.
    public static func flush(_ descriptor: Int32) -> Int32? {
        guard fcntl(descriptor, F_FULLFSYNC) != 0 else {
            return nil
        }

        return fsync(descriptor) == 0 ? nil : errno
    }

    /// When the file a status is of last changed, in microseconds since 1970.
    public static func modified(_ status: stat) -> UInt64 {
        UInt64(max(status.st_mtimespec.tv_sec, 0)) * 1_000_000 + UInt64(max(status.st_mtimespec.tv_nsec, 0) / 1000)
    }

    // MARK: Shells

    /// The bash that comes with the system, when it is too old for the shell
    /// integration (`IntegratedShell`): a Mac's is 3.2, without `PS0`, and is left as
    /// it is. A bash the person installed is elsewhere.
    static let outdatedBash: String? = "/bin/bash"

    // MARK: Certificates

    /// The files in which the certificates of the authorities can be, by which a server
    /// is known: none on macOS, which keeps them itself and always has them.
    public static let certificateFiles: [String]? = nil

    // MARK: The agent

    /// Whether `zutto-session` is the agent of this system: not on macOS, where the
    /// agent is Zutto Agent, an app of its own.
    public static let toolIsTheAgent = false

    /// The machine's id as Linux keeps it: a Mac's is never asked.
    public static var machineID: String? {
        nil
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

    /// The user's temporary folder as the system names it, with its last slash, or
    /// `nil` when the system does not say.
    ///
    /// Asked of the system, and not read from `TMPDIR`: an app that was started from
    /// a shell has that shell's, which may be another folder, and a session that was
    /// started under one name would not be found under the other. It is not resolved
    /// either: that puts `/private` in front, eight bytes of the 103 a socket's path
    /// has there.
    public static var userTemporaryFolder: String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))

        guard confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count) > 0 else {
            return nil
        }

        return String(cString: buffer)
    }

    /// Where the sockets of sessions that are asked for by name are: the folder a
    /// release build of the app keeps its sessions in, inside the user's temporary
    /// folder, which is this user's alone. Nothing runs a session by name on a Mac
    /// yet: this is for a Mac that is the remote machine.
    static var sessionFolder: String {
        (userTemporaryFolder ?? NSTemporaryDirectory()) + sessionFolderName
    }

    private static let sessionFolderName = "zutto"

    /// Whether the system's cleaner of temporary files takes a session's socket
    /// unless it is kept away. Not on macOS: what cleans the temporary folders
    /// there leaves sockets and folders alone.
    static let cleanersTakeSockets = false

    /// Keeps the system's cleaner of temporary files away from a folder, for as
    /// long as the descriptor this returns is open. macOS needs nothing for it.
    ///
    /// - Returns: `nil`: there is nothing to hold.
    static func holdAgainstCleaners(_ folder: String) -> Int32? {
        nil
    }
}

#endif
