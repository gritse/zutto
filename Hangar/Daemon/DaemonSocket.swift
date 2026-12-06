//
//  DaemonSocket.swift
//  Hangar
//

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
nonisolated enum DaemonSocket {
    static let name = "daemon"

    /// The path of the socket of a build's daemon.
    static func path(of build: SessionBuild, in sockets: SessionSockets = SessionSockets()) -> String {
        sockets.base + build.folder + "/" + name
    }
}
