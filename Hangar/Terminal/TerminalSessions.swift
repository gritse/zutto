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
final class TerminalSessions: TerminalSessionManaging {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    private var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    /// The session each tab on the relay runs in.
    private var relaySessions: [WorkspaceTab.ID: SessionID] = [:]

    /// Starts the session of a tab on the relay, and finds it again.
    private let launcher: any SessionLaunching

    /// - Parameter launcher: What starts the session of a tab on the relay. Without
    ///   one, each gets a session that `hangar-session` starts.
    init(launcher: any SessionLaunching = SessionProcessLauncher()) {
        self.launcher = launcher
    }

    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, session: sessionSide(of: tab, shell))

        keep(session, for: tab)

        // The tab keeps it between launches. Said before the shell starts, and
        // whether or not the session can be started: the tab is on the relay.
        if let id = relaySessions[tab] {
            onEvent(tab, .sessionStarted(id))
        }

        session.start(in: directory)
    }

    func rejoin(_ tab: WorkspaceTab.ID, session id: SessionID, config: Config) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, rejoining: launcher.rejoin(id, for: tab))

        relaySessions[tab] = id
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

    /// The session side of a tab whose shell runs behind the relay, in a session that
    /// is started for it, or `nil` for a tab whose terminal view runs its shell.
    private func sessionSide(of tab: WorkspaceTab.ID, _ shell: TabShellKind) -> (any ShellRelaying)? {
        guard shell == .relayed else {
            return nil
        }

        // Nothing on screen tells a tab on the relay from another, so the log does.
        let name = String(describing: tab)

        logger.notice("The shell of \(name, privacy: .public) runs in a session of its own")

        let launched = launcher.launch(for: tab)

        relaySessions[tab] = launched.id

        return launched.session
    }

    func end(_ tab: WorkspaceTab.ID) {
        let session = sessions.removeValue(forKey: tab)
        let id = relaySessions.removeValue(forKey: tab)

        session?.end()

        // A session that is there and cannot be spoken to was told nothing by that:
        // closing its tab ends it by its process. One that another Hangar shows, or
        // that is gone, is left alone.
        if let id, session?.relayed?.loss?.leavesASessionNobodyCanSpeakTo == true {
            launcher.end(id)
        }
    }

    func endNow(_ tab: WorkspaceTab.ID) {
        guard let id = relaySessions[tab], let relayed = sessions[tab]?.relayed else {
            return
        }

        // A session this tab has lost to another Hangar, or that is gone, is not
        // this tab's to end.
        guard relayed.loss == nil || relayed.loss?.leavesASessionNobodyCanSpeakTo == true else {
            return
        }

        launcher.end(id)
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
        relaySessions[newTab] = relaySessions.removeValue(forKey: tab)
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
