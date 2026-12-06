//
//  SessionBuild+Daemon.swift
//  Hangar
//

import Foundation

// A build's daemon: which build this app is, the label of the launch agent that is its
// daemon, the file in the app that describes the agent to the system (`LaunchAgents/`
// beside `Hangar/`, copied into the app's `Contents/Library/LaunchAgents`), and the
// socket the daemon listens on. This is the one place that works them out: the app,
// the daemon and `Hangar agent` all ask here.

extension SessionBuild {
    /// The build this program is, going by its bundle identifier.
    static let ofThisApp = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier)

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

    /// The socket this build's daemon listens on (`DaemonSocket`).
    var daemonSocket: String {
        DaemonSocket.path(of: self)
    }
}
