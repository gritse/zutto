//
//  DaemonSocket.swift
//  Zutto
//

/// Where the daemon of a build of Zutto Agent listens: a socket named `daemon-` and
/// the start of the agent's build (`ProgramBuild`), in the folder the sessions of
/// Zutto's build have their sockets in.
///
/// ```
/// /var/folders/…/T/zutto-debug/daemon-bc945e6c102b83b8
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

    /// The socket of another copy's daemon, of the build named by its copy's folder,
    /// beside a daemon's socket: in the same folder, as both are of one kind of build.
    public static func path(ofCopy build: String, besideDaemon daemon: String) -> String {
        SessionSocket.folder(of: daemon) + "/" + prefix + build.prefix(buildDigits)
    }
}
