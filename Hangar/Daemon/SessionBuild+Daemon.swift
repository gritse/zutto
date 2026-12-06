//
//  SessionBuild+Daemon.swift
//  Hangar
//

// The launch agent that is a build's daemon: its label, and the file in the app that
// describes it to the system (`LaunchAgents/` beside `Hangar/`, copied into the app's
// `Contents/Library/LaunchAgents`).

extension SessionBuild {
    /// The label of the launch agent that is this build's daemon: the app's bundle
    /// identifier with `.daemon`. A debug build and a release build each have one,
    /// as each has its sessions and its permissions. The tests' label names an
    /// agent that does not exist: the app holds no file for it, and no test
    /// registers an agent.
    var launchAgentLabel: String {
        switch self {
        case .release: "com.secfolder.Hangar.daemon"
        case .debug: "com.secfolder.Hangar.debug.daemon"
        case .tests: "com.secfolder.Hangar.tests.daemon"
        }
    }

    /// The name of the file in the app that describes this build's agent.
    var launchAgentPlistName: String {
        launchAgentLabel + ".plist"
    }
}
