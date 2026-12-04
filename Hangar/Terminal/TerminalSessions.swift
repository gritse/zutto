//
//  TerminalSessions.swift
//  Hangar
//

import os

/// Owns the live terminals of one window: one session per tab, each with a terminal view
/// and a login shell. A session stays alive here while its tab is off screen.
///
/// A tab on the relay has its shell in a session process, which is started here for
/// it. There is nothing else for such a tab to run in: when no process can be started,
/// the tab opens all the same and says so.
final class TerminalSessions: TerminalSessionManaging {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    private var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    /// Starts the session of a tab on the relay.
    private let launcher: any SessionLaunching

    /// - Parameter launcher: What starts the session of a tab on the relay. Without
    ///   one, each gets a `hangar-session` process.
    init(launcher: any SessionLaunching = SessionProcessLauncher()) {
        self.launcher = launcher
    }

    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, session: sessionSide(of: tab, shell))

        session.onEvent = { [weak self] tab, event in
            self?.onEvent(tab, event)
        }

        sessions[tab] = session

        session.start(in: directory)
    }

    /// The session side of a tab whose shell runs behind the relay, in a session
    /// started for it, or `nil` for a tab whose terminal view runs its shell.
    private func sessionSide(of tab: WorkspaceTab.ID, _ shell: TabShellKind) -> (any ShellRelaying)? {
        guard shell == .relayed else {
            return nil
        }

        // Nothing on screen tells a tab on the relay from another, so the log does.
        let name = String(describing: tab)

        logger.notice("The shell of \(name, privacy: .public) runs behind the relay")

        do throws(SessionLaunchError) {
            return try launcher.launch(for: tab)
        } catch {
            logger.error("The session of \(name, privacy: .public) could not be started: \(error.message, privacy: .public)")

            // The tab says so, and stays open. It does not run inside the app instead.
            return LostSession(.couldNotStart(error))
        }
    }

    /// No session outlives the app at this step, so none is there to find: the tab
    /// is told so, and gets a new one.
    func rejoin(_ tab: WorkspaceTab.ID, session: SessionID, config: Config) {
        onEvent(tab, .sessionLost(.unreachable))
    }

    func end(_ tab: WorkspaceTab.ID) {
        sessions.removeValue(forKey: tab)?.end()
    }

    /// A session ends with the app at this step: nothing is left to end.
    func endNow(_ tab: WorkspaceTab.ID) {}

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
