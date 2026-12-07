//
//  AgentSocket.swift
//  Hangar
//

/// Where Hangar Agent listens for the catalog's protocol: one socket for each Mac,
/// user and build of Hangar, named `agent`, in the folder the build's sessions have
/// their sockets in. The agent that holds the catalog's lock listens on it, whichever
/// copy it runs from.
///
/// ```
/// /var/folders/…/T/hangar/agent
/// ```
///
/// A session's socket is named by a UUID and a daemon's per-build socket begins
/// with `daemon-`, so neither can have this name.
public nonisolated enum AgentSocket {
    /// The socket's name.
    static let name = "agent"

    /// The path of the socket of Hangar's build.
    ///
    /// - Parameters:
    ///   - build: Hangar's build, which decides the folder.
    ///   - base: The folder the builds' folders are in, with its last slash.
    public static func path(of build: SessionBuild, in base: String = DaemonSocket.userTemporaryFolder) -> String {
        base + build.folder + "/" + name
    }
}
