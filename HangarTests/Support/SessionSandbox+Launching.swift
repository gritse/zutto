//
//  SessionSandbox+Launching.swift
//  HangarTests
//

@testable import Hangar

// Sessions that the sandbox's launcher starts, as the app starts them: the launcher
// does not say which process a session is, so the sandbox keeps the session, and
// finds its process through its socket afterwards.

extension SessionSandbox {
    /// Has the sandbox's launcher start a session for a tab, as the app does, and
    /// keeps the session to be ended afterwards.
    func launch(for tab: WorkspaceTab.ID) -> LaunchedSession {
        let session = launcher.launch(for: tab)

        note(session.id)
        launched.append(session)

        return session
    }

    /// Keeps a session to be ended afterwards, and its socket to be removed. Its
    /// process is found then, through the socket.
    func note(_ session: SessionID) {
        sockets.append(Self.places.path(of: session))
    }

    /// The path of the socket of a session of the tests' own.
    func socket(of session: SessionID) -> String {
        Self.places.path(of: session)
    }
}
