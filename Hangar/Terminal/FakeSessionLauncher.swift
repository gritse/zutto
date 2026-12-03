//
//  FakeSessionLauncher.swift
//  Hangar
//

/// Stands in for the starting of session processes in tests: it starts nothing, and
/// hands out session sides that record what they are told. It can be told to fail.
final class FakeSessionLauncher: SessionLaunching {
    /// The tabs a session was asked for, in order.
    private(set) var launched: [WorkspaceTab.ID] = []

    /// The session side each tab was handed.
    private(set) var sessions: [WorkspaceTab.ID: FakeRelaySession] = [:]

    /// When set, no session can be started, for this reason.
    var failure: SessionLaunchError?

    func launch(for tab: WorkspaceTab.ID) throws(SessionLaunchError) -> any ShellRelaying {
        launched.append(tab)

        if let failure {
            throw failure
        }

        let session = FakeRelaySession()

        sessions[tab] = session

        return session
    }
}
