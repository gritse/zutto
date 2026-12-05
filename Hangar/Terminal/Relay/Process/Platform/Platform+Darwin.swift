//
//  Platform+Darwin.swift
//  Hangar
//

#if canImport(Darwin)

import Darwin
import Foundation

// What `Platform` answers on macOS. How a session's process is started there is in
// `Platform+DarwinSpawning.swift`.

nonisolated extension Platform {
    // MARK: Calls whose names a type here has taken

    static func read(_ descriptor: Int32, _ buffer: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        Darwin.read(descriptor, buffer, count)
    }

    static func write(_ descriptor: Int32, _ buffer: UnsafeRawPointer?, _ count: Int) -> Int {
        Darwin.write(descriptor, buffer, count)
    }

    @discardableResult
    static func close(_ descriptor: Int32) -> Int32 {
        Darwin.close(descriptor)
    }

    /// The next connection that waits on a listening socket, or -1.
    static func accept(_ listening: Int32) -> Int32 {
        Darwin.accept(listening, nil, nil)
    }

    static func connect(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        Darwin.connect(descriptor, address, length)
    }

    static func bind(_ descriptor: Int32, _ address: UnsafePointer<sockaddr>, _ length: socklen_t) -> Int32 {
        Darwin.bind(descriptor, address, length)
    }

    static func listen(_ descriptor: Int32, _ backlog: Int32) -> Int32 {
        Darwin.listen(descriptor, backlog)
    }

    // MARK: A socket

    /// A local stream socket, or -1. It is not closed when a program is started
    /// until it is told to be: macOS cannot make it so in one step.
    static func makeStreamSocket() -> Int32 {
        socket(AF_UNIX, SOCK_STREAM, 0)
    }

    /// A local socket's address without its path. macOS wants its length in it.
    static func emptyAddress() -> sockaddr_un {
        var address = sockaddr_un()

        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        return address
    }

    /// Who is at the other end of a connection, or `nil` when the system does not
    /// say, as it does not of an end that is closed already.
    static func peer(of descriptor: Int32) -> SessionPeer? {
        var pid: pid_t = 0
        var size = socklen_t(MemoryLayout<pid_t>.size)

        guard getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0 else {
            return nil
        }

        var uid: uid_t = 0
        var gid: gid_t = 0

        guard getpeereid(descriptor, &uid, &gid) == 0 else {
            return nil
        }

        return SessionPeer(pid: pid, uid: uid)
    }

    /// Asks whether something listens on the socket at a path, by connecting to it
    /// and closing at once. macOS drops such a connection from the listener's queue,
    /// or names nobody at its other end once it is accepted, so the session that
    /// listens does not serve it.
    ///
    /// - Throws: `.noSession` when nothing listens there, and whatever else kept the
    ///   connection from being made.
    static func checkSomethingListens(at path: String) throws(SessionSocketError) {
        Darwin.close(try SessionSocket.connect(to: path))
    }

    /// Writing to the descriptor once nobody reads at its other end fails with an
    /// error, and sends this process no SIGPIPE. macOS sets that on the descriptor.
    ///
    /// - Returns: Whether it was set.
    static func keepWritesFromRaisingSIGPIPE(_ descriptor: Int32) -> Bool {
        fcntl(descriptor, F_SETNOSIGPIPE, 1) >= 0
    }

    /// Gives the file at one path another name, unless something has that name
    /// already: a rename that replaces nothing. The first name is gone when it
    /// worked.
    ///
    /// - Returns: `nil` when it worked, and otherwise the system's `errno`, which is
    ///   `EEXIST` when the name is taken.
    static func name(_ temporary: String, asUnused path: String) -> Int32? {
        renamex_np(temporary, path, UInt32(RENAME_EXCL)) == 0 ? nil : errno
    }

    /// The system's call that gives the name, for a message about its failure.
    static let namingCall = "rename"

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

    // MARK: Where things are

    /// The user's temporary folder as the system names it, with its last slash, or
    /// `nil` when the system does not say.
    ///
    /// Asked of the system, and not read from `TMPDIR`: an app that was started from
    /// a shell has that shell's, which may be another folder, and a session that was
    /// started under one name would not be found under the other. It is not resolved
    /// either: that puts `/private` in front, eight bytes of the 103 a socket's path
    /// has there.
    static var userTemporaryFolder: String? {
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

    private static let sessionFolderName = "hangar"

    /// Keeps the system's cleaner of temporary files away from a folder. macOS
    /// needs nothing for it: what cleans the temporary folders there leaves sockets
    /// and folders alone (`docs/server-research.md`, section 12.7).
    ///
    /// - Returns: A descriptor to keep open for as long as the folder is to be left
    ///   alone, which on macOS is none.
    static func holdAgainstCleaners(_ folder: String) -> Int32? {
        nil
    }
}

#endif
