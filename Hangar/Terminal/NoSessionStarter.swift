//
//  NoSessionStarter.swift
//  Hangar
//

import HangarRelay

/// Starts no session: this Mac's sessions are its agent's, started for its catalog
/// when a Hangar asks for one on the agent's socket (0.6), and a tab of the catalog
/// only connects to its session. A start that comes here anyway fails as one the
/// daemon refused.
final class NoSessionStarter: SessionStarting {
    func start(socket: String) async throws(SessionLaunchError) {
        throw .startFailed(status: SessionExitStatus.noSession, message: "this Mac's sessions are started by its agent, for its catalog")
    }
}
