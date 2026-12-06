//
//  SessionBuild+Daemon.swift
//  Hangar
//

import Foundation

// Which build this program is, Hangar or the Hangar Agent inside it, and the names
// that follow from it for the agent's copies and their launch agents. This is the one
// place that works them out.

public nonisolated extension SessionBuild {
    /// The build this program is, going by its bundle identifier: Hangar's, or that
    /// of the Hangar that holds this agent, which has the same build.
    static let ofThisApp = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier)

    /// The folder in Application Support that has this build's copies of Hangar
    /// Agent in `Agents/`. The tests' build names one that no build uses: no test
    /// copies an agent there.
    var supportFolder: String {
        switch self {
        case .release: "Hangar"
        case .debug: "Hangar.debug"
        case .tests: "Hangar.tests"
        }
    }

    /// The label of the launch agent of a copy of Hangar Agent of this build, before
    /// the agent's build: Hangar Agent's bundle identifier and a dot.
    var agentLabelPrefix: String {
        switch self {
        case .release: "com.secfolder.Hangar.agent."
        case .debug: "com.secfolder.Hangar.debug.agent."
        case .tests: "com.secfolder.Hangar.tests.agent."
        }
    }
}
