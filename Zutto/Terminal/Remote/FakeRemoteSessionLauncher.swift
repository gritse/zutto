//
//  FakeRemoteSessionLauncher.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// Stands in for the attaching to sessions on other machines, in tests, in previews and
/// in the app while it hosts the unit tests: it runs no `ssh`, records what it was
/// asked, and hands out session sides that record what they are told. It can be told
/// that a machine is not reached.
final class FakeRemoteSessionLauncher: RemoteSessionLaunching {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case attach(String?, WorkspaceTab.ID, on: RemoteMachine)
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// Whether each tab's window took its session back from another Zutto when it
    /// was connected last.
    private(set) var takingBack: [WorkspaceTab.ID: Bool] = [:]

    /// The session side each tab was handed last.
    private(set) var sessions: [WorkspaceTab.ID: FakeRelaySession] = [:]

    /// The machines that are not reached, by name: a session on one cannot be
    /// attached to.
    var unreached: Set<RemoteMachine.ID> = []

    /// What a machine that is not reached is lost with.
    static let notReached = SessionLaunchError.hostNotReached(reason: "ssh: connect to host: No route to host")

    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine, takingBack: Bool) -> any ShellRelaying {
        let side = makeSession(for: tab)

        self.takingBack[tab] = takingBack

        calls.append(.attach(socket, tab, on: machine))

        if unreached.contains(machine.id) {
            side.lose(.couldNotReach(Self.notReached))
        } else if socket == nil {
            side.lose(.unreachable)
        }

        return side
    }

    /// A session side that stands for a session on another machine.
    private func makeSession(for tab: WorkspaceTab.ID) -> FakeRelaySession {
        let session = FakeRelaySession()

        session.isOnThisMac = false
        sessions[tab] = session

        return session
    }
}
