//
//  DaemonPlace.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Where a copy of Hangar Agent of one build is, and what is named after its build:
/// its folder, its launch agent's label and file, and its daemon's socket.
///
/// ```
/// ~/Library/Application Support/Hangar/Agents/<build>/
///     Hangar Agent.app
///     com.secfolder.Hangar.agent.<build>.plist      label com.secfolder.Hangar.agent.<build>
/// ```
///
/// A debug build of Hangar has its copies in `Hangar.debug/` and labels with
/// `.debug`, as it has its own sessions. Each build of the agent has a folder of its
/// own, which stays where it is for as long as a process runs from it.
nonisolated struct DaemonPlace: Equatable, Sendable {
    /// Hangar's build, which decides the folders and the label.
    let build: SessionBuild

    /// The build of the agent in this place.
    let agent: ProgramBuild

    /// The folder all copies of Hangar's build are in, `…/Agents`.
    let agents: String

    /// The folder the builds' folders of sockets are in (`DaemonSocket`).
    var socketBase = DaemonSocket.userTemporaryFolder

    /// The name of the agent's bundle in its folder.
    static let bundleName = "Hangar Agent.app"

    /// The folder a build of Hangar keeps its copies in, in Application Support.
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

    /// The copy's launch agent's label: Hangar Agent's bundle identifier and the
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
