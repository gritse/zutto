//
//  FakeSessionLauncher.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Stands in for the starting of sessions in tests, and in the app while it hosts the
/// unit tests: it starts nothing, records what it was asked, and hands out session
/// sides that record what they are told. It can be told to fail, and that a session is
/// gone.
final class FakeSessionLauncher: SessionLaunching {
    /// One thing the fake was asked.
    enum Call: Equatable {
        case launch(WorkspaceTab.ID)
        case rejoin(SessionID, WorkspaceTab.ID)
        case end(SessionID)
    }

    /// Everything the fake was asked, in order.
    private(set) var calls: [Call] = []

    /// What each tab's window said in its `hello` when it was connected last.
    private(set) var hellos: [WorkspaceTab.ID: WireHello] = [:]

    /// The session side each tab was handed last.
    private(set) var sessions: [WorkspaceTab.ID: FakeRelaySession] = [:]

    /// The session each tab was started.
    private(set) var started: [WorkspaceTab.ID: SessionID] = [:]

    /// When set, no session can be started, for this reason: the session side that
    /// is handed out is lost from the start.
    var failure: SessionLaunchError?

    /// The sessions that are not there any more: whoever looks for one of them is
    /// handed a session side that is lost as unreachable.
    var gone: Set<SessionID> = []

    /// The build the sessions this hands out belong to.
    var build = SessionBuild.tests

    /// The tabs a session was started for, in order.
    var launched: [WorkspaceTab.ID] {
        calls.compactMap { call in
            guard case .launch(let tab) = call else {
                return nil
            }

            return tab
        }
    }

    func launch(for tab: WorkspaceTab.ID) -> LaunchedSession {
        let id = SessionID(build: build, uuid: UUID())
        let session = FakeRelaySession()

        calls.append(.launch(tab))
        sessions[tab] = session
        started[tab] = id

        if let failure {
            session.lose(.couldNotStart(failure))
        }

        return LaunchedSession(id: id, session: session)
    }

    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, saying hello: WireHello) -> any ShellRelaying {
        let side = FakeRelaySession()

        hellos[tab] = hello

        calls.append(.rejoin(session, tab))
        sessions[tab] = side

        if gone.contains(session) {
            side.lose(.unreachable)
        }

        return side
    }

    func end(_ session: SessionID) {
        calls.append(.end(session))
    }
}
