//
//  DaemonSocket.swift
//  Hangar
//

import Foundation

/// Where the daemon of a build of Hangar Agent listens: a socket named `daemon-` and
/// the start of the agent's build (`ProgramBuild`), in the folder the sessions of
/// Hangar's build have their sockets in.
///
/// ```
/// /var/folders/…/T/hangar-debug/daemon-bc945e6c102b83b8
/// ```
///
/// Each copy of the agent has a daemon of its own, so the daemons of an older and a
/// newer agent listen side by side. A session's socket is named by a UUID, so no
/// session's can have such a name. The path is 85 bytes of the 103 an address holds:
/// so the name has the first 16 digits of the build, which tell builds apart as well
/// as all of them.
public nonisolated enum DaemonSocket {
    /// What every daemon's socket's name begins with.
    static let prefix = "daemon-"

    /// How many digits of the build the name has.
    static let buildDigits = 16

    /// The user's temporary folder as the system names it, with its last slash: asked
    /// of the system, not read from `TMPDIR`, and not resolved (`Platform`). The
    /// builds' folders are in it, with the sessions' sockets and the daemons'.
    public static var userTemporaryFolder: String {
        Platform.userTemporaryFolder ?? NSTemporaryDirectory()
    }

    /// The path of the socket of the daemon of an agent's build.
    ///
    /// - Parameters:
    ///   - build: Hangar's build, which decides the folder.
    ///   - agent: The build of the agent whose daemon it is.
    ///   - base: The folder the builds' folders are in, with its last slash.
    public static func path(of build: SessionBuild, agent: ProgramBuild, in base: String = userTemporaryFolder) -> String {
        base + build.folder + "/" + prefix + agent.text.prefix(buildDigits)
    }

    /// The socket of another copy's daemon, of the build named by its copy's folder,
    /// beside a daemon's socket: in the same folder, as both are of one kind of build.
    public static func path(ofCopy build: String, besideDaemon daemon: String) -> String {
        SessionSocket.folder(of: daemon) + "/" + prefix + build.prefix(buildDigits)
    }
}
