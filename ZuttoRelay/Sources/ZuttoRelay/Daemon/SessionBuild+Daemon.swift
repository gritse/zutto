//
//  SessionBuild+Daemon.swift
//  Zutto
//

import Foundation

// Which build this program is, Zutto or the Zutto Agent inside it, and the names
// that follow from it for the agent's copies and their launch agents. This is the one
// place that works them out.

public nonisolated extension SessionBuild {
    /// The build this program is, going by its bundle identifier: Zutto's, or that
    /// of the Zutto that holds this agent, which has the same build.
    static let ofThisApp = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier)

    /// The folder in Application Support that has this build's copies of Zutto
    /// Agent in `Agents/`. The tests' build names one that no build uses: no test
    /// copies an agent there.
    var supportFolder: String {
        switch self {
        case .release: "Zutto"
        case .debug: "Zutto.debug"
        case .tests: "Zutto.tests"
        }
    }

    /// The label of the launch agent of a copy of Zutto Agent of this build, before
    /// the agent's build: Zutto Agent's bundle identifier and a dot.
    var agentLabelPrefix: String {
        switch self {
        case .release: "com.secfolder.Zutto.agent."
        case .debug: "com.secfolder.Zutto.debug.agent."
        case .tests: "com.secfolder.Zutto.tests.agent."
        }
    }
}
