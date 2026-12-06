//
//  SessionBuild+Agent.swift
//  Hangar
//

// The launch agent that is a build's daemon: its label, and the file in the app that
// describes it to the system (`LaunchAgents/` beside `Hangar/`, copied into the app's
// `Contents/Library/LaunchAgents`).

extension SessionBuild {
    /// The label of the launch agent that is this build's daemon: the app's bundle
    /// identifier with `.daemon`. A debug build and a release build each have one,
    /// as each has its sessions and its permissions. The tests have none: no test
    /// registers an agent.
    var agentLabel: String? {
        switch self {
        case .release: "com.secfolder.Hangar.daemon"
        case .debug: "com.secfolder.Hangar.debug.daemon"
        case .tests: nil
        }
    }

    /// The name of the file in the app that describes this build's agent.
    var agentPlistName: String? {
        agentLabel.map { $0 + ".plist" }
    }
}
