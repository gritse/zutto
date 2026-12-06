//
//  FakeSessionStarter.swift
//  Hangar
//

/// Starts nothing, and records the sockets it was asked to start a session on. It can
/// be told to fail.
final class FakeSessionStarter: SessionStarting {
    /// The sockets a session was asked for, in order.
    private(set) var started: [String] = []

    /// When set, no session can be started, for this reason.
    var failure: SessionLaunchError?

    func start(socket: String) async throws(SessionLaunchError) {
        started.append(socket)

        if let failure {
            throw failure
        }
    }
}
