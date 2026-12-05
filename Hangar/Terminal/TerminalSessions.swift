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

    private var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    /// Starts the session of a tab on the relay on this Mac, and finds it again.
    private let launcher: any SessionLaunching

    /// Starts the session of a tab on another machine, and finds it again.
    private let remote: any RemoteSessionLaunching

    /// - Parameters:
    ///   - launcher: What starts the session of a tab on the relay. Without one,
    ///     each gets a session that `hangar-session` starts.
    ///   - remote: What starts the session of a tab on another machine. Whoever
    ///     makes this says what: nothing here reaches a machine by default.
    init(
        launcher: any SessionLaunching = SessionProcessLauncher(),
        remote: any RemoteSessionLaunching
    ) {
        self.launcher = launcher
        self.remote = remote
    }

    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?, on place: SessionPlace) {
        guard sessions[tab] == nil else {
            return
        }

        // A tab on another machine has nothing else to run in than a session there.
        guard shell == .relayed || place != .thisMac else {
            let session = TerminalSession(tab: tab, config: config)

            keep(session, for: tab)
            session.start(in: directory)

            return
        }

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

    func focus(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.focus()
    }

    func clear(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.clear()
    }

    func search(
        for text: String,
        isCaseSensitive: Bool,
        _ direction: SearchDirection,
        in tab: WorkspaceTab.ID
    ) -> SearchMatches {
        sessions[tab]?.search(for: text, isCaseSensitive: isCaseSensitive, direction) ?? SearchMatches(index: 0, total: 0)
    }

    func clearSearch(in tab: WorkspaceTab.ID) {
        sessions[tab]?.clearSearch()
    }

    func selectedText(in tab: WorkspaceTab.ID) -> String? {
        sessions[tab]?.selectedText
    }

    func enter(_ command: String, in tab: WorkspaceTab.ID) {
        sessions[tab]?.enter(command)
    }

    func showExitMessage(in tab: WorkspaceTab.ID, code: Int32?) {
        sessions[tab]?.showExitMessage(code: code)
    }

    func runningProcess(in tab: WorkspaceTab.ID) -> String? {
        sessions[tab]?.runningProcess
    }

    func foregroundProgram(in tab: WorkspaceTab.ID) -> RunningProgram? {
        sessions[tab]?.foregroundProgram
    }

    func currentDirectory(in tab: WorkspaceTab.ID) -> String? {
        sessions[tab]?.currentDirectory
    }

    func terminal(for tab: WorkspaceTab.ID) -> (any TabTerminal)? {
        sessions[tab]?.terminal
    }
}
