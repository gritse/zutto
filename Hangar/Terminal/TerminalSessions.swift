//
//  TerminalSessions.swift
//  Hangar
//

import os

/// Owns the live terminals of one window: one session per tab, each with a terminal view
/// and a login shell. A session stays alive here while its tab is off screen.
///
/// A tab on the relay has its shell in a session that outlives the app, which is started
/// here for it, and found again here after a launch. There is nothing else for such a
/// tab to run in: when no session can be started, the tab opens all the same and says
/// so.
///
/// A session is on this Mac or on another machine, which whoever asks says with the
/// machine. That decides which of two launchers starts and finds it. Everything after
/// that is the same: the tab is handed a session side, and speaks the protocol to it.
final class TerminalSessions: TerminalSessionManaging {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    /// The session of each tab that has one. What is asked of a running session is
    /// in `TerminalSessions+Asking.swift`, which is why this is not private.
    private(set) var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    /// Starts the session of a tab on the relay on this Mac, and finds it again.
    private let launcher: any SessionLaunching

    /// Starts the session of a tab on another machine, and finds it again.
    private let remote: any RemoteSessionLaunching

    /// Has the system ask whether Hangar may reach the local network, the first
    /// time a session is started: a program in a session, and `ssh` to a machine
    /// there, reach it with Hangar's permission.
    private let localNetwork: any LocalNetworkAsking

    /// - Parameters:
    ///   - launcher: What starts the session of a tab on the relay on this Mac.
    ///   - remote: What starts the session of a tab on another machine. Whoever
    ///     makes this says what: nothing here starts a session by default, on
    ///     this Mac or on a machine.
    ///   - localNetwork: What has the system ask about the local network.
    init(
        launcher: any SessionLaunching,
        remote: any RemoteSessionLaunching,
        localNetwork: any LocalNetworkAsking
    ) {
        self.launcher = launcher
        self.remote = remote
        self.localNetwork = localNetwork
    }

    /// Whether a tab's shell runs in a session, and not in the tab's own view: a
    /// tab on the relay, and every tab on another machine, which has nothing else
    /// to run in.
    nonisolated static func runsInASession(_ shell: TabShellKind, on place: SessionPlace) -> Bool {
        shell == .relayed || place != .thisMac
    }

    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?, on place: SessionPlace) {
        guard sessions[tab] == nil else {
            return
        }

        guard Self.runsInASession(shell, on: place) else {
            let session = TerminalSession(tab: tab, config: config)

            keep(session, for: tab)
            session.start(in: directory)

            return
        }

        // Before the first session ever: the person is asked once, by the system.
        localNetwork.askOnce()

        // Nothing on screen tells a tab on the relay from another, so the log does.
        let name = String(describing: tab)

        logger.notice("The shell of \(name, privacy: .public) runs in a session of its own")

        let launched = launch(for: tab, on: place)
        let session = TerminalSession(tab: tab, config: config, session: launched.session)

        keep(session, for: tab)

        // The tab keeps which session it is, in its state and between launches.
        // Said before the shell starts, and whether or not the session can be
        // started: the tab is on the relay.
        onEvent(tab, .sessionStarted(launched.id))

        session.start(in: directory)
    }

    func rejoin(_ tab: WorkspaceTab.ID, session id: SessionID, config: Config, on place: SessionPlace) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, rejoining: rejoin(id, for: tab, on: place))

        keep(session, for: tab)

        // The tab's first view, painted by the session as it is now. A session that
        // is gone paints nothing: the tab reports the loss.
        session.reattach()
    }

    /// Keeps a tab's session, and hands on what it reports.
    private func keep(_ session: TerminalSession, for tab: WorkspaceTab.ID) {
        session.onEvent = { [weak self] tab, event in
            self?.onEvent(tab, event)
        }

        sessions[tab] = session
    }

    func end(_ tab: WorkspaceTab.ID) {
        sessions.removeValue(forKey: tab)?.end()
    }

    func endNow(_ tab: WorkspaceTab.ID, session: SessionID, on place: SessionPlace) {
        switch place {
        case .thisMac: launcher.end(session)
        case .machine(let machine): remote.end(session, on: machine)
        }
    }

    /// Has the launcher of the place start a session for the tab.
    private func launch(for tab: WorkspaceTab.ID, on place: SessionPlace) -> LaunchedSession {
        switch place {
        case .thisMac: launcher.launch(for: tab)
        case .machine(let machine): remote.launch(for: tab, on: machine)
        }
    }

    /// Has the launcher of the place find a session a tab ran in before.
    private func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, on place: SessionPlace) -> any ShellRelaying {
        switch place {
        case .thisMac: launcher.rejoin(session, for: tab)
        case .machine(let machine): remote.rejoin(session, for: tab, on: machine)
        }
    }

    func letGo(_ tab: WorkspaceTab.ID) {
        sessions.removeValue(forKey: tab)?.letGo()
    }


    func move(_ tab: WorkspaceTab.ID, to newTab: WorkspaceTab.ID) {
        guard sessions[newTab] == nil, let session = sessions.removeValue(forKey: tab) else {
            let from = String(describing: tab)
            let to = String(describing: newTab)

            logger.error("No session moved from \(from, privacy: .public) to \(to, privacy: .public)")

            return
        }

        session.move(to: newTab)
        sessions[newTab] = session
    }

    func reattach(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.reattach()
    }

    func detach(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.detach()
    }

    func apply(_ config: Config) {
        for session in sessions.values {
            session.apply(config)
        }
    }
}
