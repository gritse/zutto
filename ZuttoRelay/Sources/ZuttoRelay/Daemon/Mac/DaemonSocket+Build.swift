//
//  DaemonSocket+Build.swift
//  Zutto
//

import Foundation

// Where the daemon of a build of Zutto Agent listens on a Mac: in the user's temporary
// folder.

public nonisolated extension DaemonSocket {
    /// The user's temporary folder as the system names it, with its last slash: asked
    /// of the system, not read from `TMPDIR`, and not resolved (`Platform`). The
    /// builds' folders are in it, with the sessions' sockets and the daemons'.
    static var userTemporaryFolder: String {
        Platform.userTemporaryFolder ?? NSTemporaryDirectory()
    }

    /// The path of the socket of the daemon of an agent's build.
    ///
    /// - Parameters:
    ///   - build: Zutto's build, which decides the folder.
    ///   - agent: The build of the agent whose daemon it is.
    ///   - base: The folder the builds' folders are in, with its last slash.
    static func path(of build: SessionBuild, agent: ProgramBuild, in base: String = userTemporaryFolder) -> String {
        base + build.folder + "/" + prefix + agent.text.prefix(buildDigits)
    }
}
