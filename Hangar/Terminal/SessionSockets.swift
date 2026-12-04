//
//  SessionSockets.swift
//  Hangar
//

import Darwin
import Foundation

/// Where the sockets of sessions are: one folder for each build of Hangar, inside the
/// user's temporary folder, and in it a socket named by its session's id.
///
/// ```
/// /var/folders/…/T/hangar-debug/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91
/// ```
///
/// A socket's path holds 103 bytes (`SessionSocket.maxPathLength`). With the 49 bytes
/// of a user's temporary folder on macOS, the longest of these is 98: which is why the
/// folders' names are short, and a socket's name has no suffix.
///
/// No file is kept beside a socket. macOS removes regular files from the temporary
/// folder after three days without use, also while a session still runs, and leaves
/// sockets alone (`docs/server-research.md`, section 12.7).
nonisolated struct SessionSockets: Equatable, Sendable {
    /// The folder the builds' folders are in, with its last slash.
    let base: String

    /// - Parameter base: The folder the builds' folders are in. Without one, the
    ///   user's temporary folder.
    init(base: String = SessionSockets.userTemporaryFolder) {
        self.base = base.hasSuffix("/") ? base : base + "/"
    }

    /// The path of a session's socket.
    func path(of session: SessionID) -> String {
        base + session.build.folder + "/" + session.uuid.uuidString
    }

    /// The user's temporary folder as the system names it, with its last slash.
    ///
    /// Asked of the system, and not read from `TMPDIR`: an app that was started from
    /// a shell has that shell's, which may be another folder, and a session that was
    /// started under one name would not be found under the other. It is not resolved
    /// either: that puts `/private` in front, eight bytes of the 103.
    static var userTemporaryFolder: String {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))

        guard confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count) > 0 else {
            return NSTemporaryDirectory()
        }

        return String(cString: buffer)
    }
}
