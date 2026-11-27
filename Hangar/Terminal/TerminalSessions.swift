//
//  TerminalSessions.swift
//  Hangar
//

/// Owns the live terminals of one window: one session per tab, each with a terminal view
/// and a login shell. A session stays alive here while its tab is off screen.
final class TerminalSessions: TerminalSessionManaging {
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    private var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    func start(_ tab: WorkspaceTab.ID, config: Config, directory: String?) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config)

        session.onEvent = { [weak self] tab, event in
            self?.onEvent(tab, event)
        }

        sessions[tab] = session

        session.start(in: directory)
    }

    func end(_ tab: WorkspaceTab.ID) {
        sessions.removeValue(forKey: tab)?.end()
    }

    func apply(_ config: Config) {
        for session in sessions.values {
            session.terminal.config = config
        }
    }

    func focus(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.focus()
    }

    func clear(_ tab: WorkspaceTab.ID) {
        sessions[tab]?.clear()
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

    func terminal(for tab: WorkspaceTab.ID) -> HangarTerminalView? {
        sessions[tab]?.terminal
    }
}
