//
//  DaemonPlace.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// Where a copy of Zutto Agent of one build is, and what is named after its build:
/// its folder, its launch agent's label and file, and its daemon's socket.
///
/// ```
/// ~/Library/Application Support/Zutto/Agents/<build>/
///     Zutto Agent.app
///     com.secfolder.Zutto.agent.<build>.plist      label com.secfolder.Zutto.agent.<build>
/// ```
///
/// A debug build of Zutto has its copies in `Zutto.debug/` and labels with
/// `.debug`, as it has its own sessions. Each build of the agent has a folder of its
/// own, which stays where it is for as long as a process runs from it.
nonisolated struct DaemonPlace: Equatable, Sendable {
    /// Zutto's build, which decides the folders and the label.
    let build: SessionBuild

    /// The build of the agent in this place.
    let agent: ProgramBuild

    /// The folder all copies of Zutto's build are in, `…/Agents`.
    let agents: String

    /// The folder the builds' folders of sockets are in (`DaemonSocket`).
    var socketBase = DaemonSocket.userTemporaryFolder

    /// The name of the agent's bundle in its folder.
    static let bundleName = "Zutto Agent.app"

    /// The folder a build of Zutto keeps its copies in, in Application Support.
    static func agentsFolder(of build: SessionBuild, in support: URL = .applicationSupportDirectory) -> String {
        support.appending(path: build.supportFolder).appending(path: "Agents").path
    }

    /// The copy's folder, named by the agent's build.
    var folder: String {
        agents + "/" + agent.text
    }

    /// The copied bundle.
    var bundle: String {
        folder + "/" + Self.bundleName
    }

    /// The copy's program, which its launch agent runs with `daemon`.
    var executable: String {
        DaemonProgram.executable(inBundle: bundle)
    }

    /// The copy's launch agent's label: Zutto Agent's bundle identifier and the
    /// agent's build.
    var label: String {
        build.agentLabelPrefix + agent.text
    }

    /// The file that describes the copy's launch agent to the system, beside the copy.
    var plist: String {
        folder + "/" + label + ".plist"
    }

    /// The socket the copy's daemon listens on.
    var socket: String {
        DaemonSocket.path(of: build, agent: agent, in: socketBase)
    }
}
