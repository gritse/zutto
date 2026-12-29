//
//  SSHControlPath.swift
//  Zutto
//

import CryptoKit
import Foundation
import ZuttoRelay

/// Where the socket of the one connection to a machine is, through which `ssh` runs
/// every command for that machine's tabs.
///
/// ```
/// /var/folders/…/T/zutto-ssh/3f9a1c0277e44b19
/// ```
///
/// The name is made of the machine's name and its destination together. `ssh` uses a
/// connection it finds at the path whatever destination it is given, so a machine
/// whose destination changed has to get another path, or its tabs would go on to the
/// machine it was before. A name alone would not do for a file either: it can be
/// long, and can hold a slash. And two machines may share a destination.
///
/// The folder is the person's alone: whoever can put a socket there is who `ssh`
/// would speak to.
nonisolated struct SSHControlPath: Equatable, Sendable {
    /// The folder the socket is in, without a slash at its end.
    let folder: String

    /// The socket's name: sixteen hexadecimal digits.
    let name: String

    /// How long a path may be. While it sets a connection up, `ssh` binds a socket
    /// at the path with seventeen bytes added, and a socket's address holds 103.
    static let longestPath = 86

    /// The name of the folder inside the user's temporary folder.
    static let folderName = "zutto-ssh"

    /// A socket of this name in this folder, for a test that keeps it in a folder
    /// of its own.
    init(folder: String, name: String) {
        self.folder = folder
        self.name = name
    }

    /// - Parameters:
    ///   - machine: The machine the connection is to.
    ///   - temporaryFolder: The user's temporary folder. Where a path in it would be
    ///     too long, the socket goes into a folder in `/tmp` named with the user's id.
    ///   - user: The user's id, for that folder's name.
    init(
        for machine: RemoteMachine,
        temporaryFolder: String = SessionSockets.userTemporaryFolder,
        user: uid_t = getuid()
    ) {
        // A Mac's connection is another one than the same destination's as Linux, with
        // options of its own: a machine whose kind changes never rides the other's.
        let kind = machine.kind == .mac ? "\0mac" : ""
        let digest = SHA256.hash(data: Data((machine.name + "\0" + machine.destination.text + kind).utf8))

        name = digest.prefix(8).map { byte in
            let digits = String(byte, radix: 16)

            return digits.count == 1 ? "0" + digits : digits
        }.joined()

        let base = temporaryFolder.hasSuffix("/") ? temporaryFolder : temporaryFolder + "/"
        let usual = base + Self.folderName

        folder = (usual + "/" + name).utf8.count <= Self.longestPath ? usual : "/tmp/\(Self.folderName)-\(user)"
    }

    /// The socket's path, as the system has it.
    var path: String {
        folder + "/" + name
    }

    /// The path as `ssh` is given it. `ssh` reads a percent sign in it as the start
    /// of something to fill in, so each is doubled: each one as `ssh` sees it, also
    /// one with a combining mark after it, which is another character to Swift.
    var argument: String {
        path.replacingOccurrences(of: "%", with: "%%", options: .literal)
    }

    /// Ends the `ssh` that listens on the socket, without asking it, and takes the socket
    /// away. For one that does not go when it is told: left alone with its socket taken
    /// away, it would take the next one's from the same path once it ends after all.
    /// Killed, it takes nothing away. Without one there nothing happens.
    func endKeeper() {
        if let keeper {
            kill(keeper, SIGKILL)
        }

        unlink(path)
    }

    /// The process of this user's that listens on the socket, as the system has it, or
    /// `nil` when none does. It is asked of nobody, so one that hangs is found too.
    var keeper: pid_t? {
        guard let descriptor = try? SessionSocket.connect(to: path) else {
            return nil
        }

        defer {
            close(descriptor)
        }

        var pid: pid_t = 0
        var size = socklen_t(MemoryLayout<pid_t>.size)
        var uid: uid_t = 0
        var gid: gid_t = 0

        guard getsockopt(descriptor, SOL_LOCAL, LOCAL_PEERPID, &pid, &size) == 0,
              getpeereid(descriptor, &uid, &gid) == 0, uid == getuid(), pid > 0, pid != getpid() else {
            return nil
        }

        return pid
    }

    /// Makes the folder, for the person alone, and sees that it is that: theirs, a
    /// folder and nobody else's to use. One that is there and is not so is left as
    /// it is, and not used.
    ///
    /// - Returns: Whether `ssh` can keep its connection there.
    func prepareFolder() -> Bool {
        let onlyThePerson: mode_t = 0o700

        guard mkdir(folder, onlyThePerson) == 0 || errno == EEXIST else {
            return false
        }

        var status = stat()

        guard lstat(folder, &status) == 0 else {
            return false
        }

        return status.st_mode & S_IFMT == S_IFDIR && status.st_uid == getuid() && status.st_mode & 0o077 == 0
    }
}
