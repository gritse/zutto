//
//  DaemonSocket.swift
//  Hangar
//

import Foundation

/// Where the daemon of a build of Hangar listens: a socket named `daemon` in the
/// folder that build's sessions have their sockets in.
///
/// ```
/// /var/folders/…/T/hangar-debug/daemon
/// ```
///
/// A session's socket is named by a UUID, so no session's can have this name. A debug
/// build and a release build each have a daemon of their own, as each has its
/// sessions. The path is 68 bytes of the 103 an address holds.
public nonisolated enum DaemonSocket {
    static let name = "daemon"

    /// The user's temporary folder as the system names it, with its last slash: asked
    /// of the system, not read from `TMPDIR`, and not resolved (`Platform`). The
    /// builds' folders are in it, with the sessions' sockets and the daemons'.
    public static var userTemporaryFolder: String {
        Platform.userTemporaryFolder ?? NSTemporaryDirectory()
    }

    /// The path of the socket of a build's daemon.
    ///
    /// - Parameter base: The folder the builds' folders are in, with its last slash.
    public static func path(of build: SessionBuild, in base: String = userTemporaryFolder) -> String {
        base + build.folder + "/" + name
    }
}
