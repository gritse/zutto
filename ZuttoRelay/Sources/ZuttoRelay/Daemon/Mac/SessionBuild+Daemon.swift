//
//  SessionBuild+Daemon.swift
//  Zutto
//

import Foundation

// Which build this program is, Zutto or the Zutto Agent inside it, and the labels
// that follow from it for the launch agents of the agent's copies. The folder of the
// copies is with what both ends say (`SessionBuild+SupportFolder`).

public nonisolated extension SessionBuild {
    /// The build this program is, going by its bundle identifier: Zutto's, or that
    /// of the Zutto that holds this agent, which has the same build.
    static let ofThisApp = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier)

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
