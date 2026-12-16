//
//  AgentSocket+Build.swift
//  Zutto
//

// Where the agent of a build of Zutto listens on a Mac: in the user's temporary folder.

public nonisolated extension AgentSocket {
    /// The path of the socket of Zutto's build.
    ///
    /// - Parameters:
    ///   - build: Zutto's build, which decides the folder.
    ///   - base: The folder the builds' folders are in, with its last slash.
    static func path(of build: SessionBuild, in base: String = DaemonSocket.userTemporaryFolder) -> String {
        base + build.folder + "/" + name
    }
}
