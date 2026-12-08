//
//  FakeRemoteSessionLauncher.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Stands in for the starting of sessions on other machines, in tests, in previews and
/// in the app while it hosts the unit tests: it runs no `ssh`, records what it was
/// asked, and hands out session sides that record what they are told. It can be told
/// that a machine is not reached, and that a session is gone.
final class FakeRemoteSessionLauncher: RemoteSessionLaunching {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case launch(WorkspaceTab.ID, on: RemoteMachine)
        case rejoin(SessionID, WorkspaceTab.ID, on: RemoteMachine)
        case attach(String?, WorkspaceTab.ID, on: RemoteMachine)
        case end(SessionID, on: RemoteMachine)
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// What each tab's window said in its `hello` when it was connected last.
    private(set) var hellos: [WorkspaceTab.ID: WireHello] = [:]

    /// The session side each tab was handed last.
    private(set) var sessions: [WorkspaceTab.ID: FakeRelaySession] = [:]

    /// The session each tab was started.
    private(set) var started: [WorkspaceTab.ID: SessionID] = [:]

    /// The machines that are not reached, by name: a session on one cannot be
    /// started, and one that was started before cannot be asked for.
    var unreached: Set<RemoteMachine.ID> = []

    /// The sessions that are not there any more, on a machine that answers.
    var gone: Set<SessionID> = []

    /// The build the sessions this hands out belong to.
    var build = SessionBuild.tests

    /// What a machine that is not reached is lost with.
    static let notReached = SessionLaunchError.hostNotReached(reason: "ssh: connect to host: No route to host")

    func launch(for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> LaunchedSession {
        let id = SessionID(build: build, uuid: UUID())
        let session = makeSession(for: tab)

        calls.append(.launch(tab, on: machine))
        started[tab] = id

        if unreached.contains(machine.id) {
            session.lose(.couldNotStart(Self.notReached))
        }

        return LaunchedSession(id: id, session: session)
    }

    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> any ShellRelaying {
        let side = makeSession(for: tab)

        calls.append(.rejoin(session, tab, on: machine))

        if unreached.contains(machine.id) {
            side.lose(.couldNotReach(Self.notReached))
        } else if gone.contains(session) {
            side.lose(.unreachable)
        }

        return side
    }

    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine, saying hello: WireHello) -> any ShellRelaying {
        let side = makeSession(for: tab)

        hellos[tab] = hello

        calls.append(.attach(socket, tab, on: machine))

        if unreached.contains(machine.id) {
            side.lose(.couldNotReach(Self.notReached))
        } else if socket == nil {
            side.lose(.unreachable)
        }

        return side
    }

    func end(_ session: SessionID, on machine: RemoteMachine) {
        calls.append(.end(session, on: machine))
    }

    /// A session side that stands for a session on another machine.
    private func makeSession(for tab: WorkspaceTab.ID) -> FakeRelaySession {
        let session = FakeRelaySession()

        session.isOnThisMac = false
        sessions[tab] = session

        return session
    }
}
