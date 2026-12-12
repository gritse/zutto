//
//  TerminalSessions.swift
//  Zutto
//

import ZuttoRelay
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
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Terminal")

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    var onImagesPasted: (WorkspaceTab.ID, ImagePasteTrigger, ImagePasteKey) -> Void = { _, _, _ in }

    var onClipboardAsked: (WorkspaceTab.ID, ClipboardAsk) -> Void = { _, _ in }

    /// The session of each tab that has one. What is asked of a running session is
    /// in `TerminalSessions+Asking.swift`, which is why this is not private.
    private(set) var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    /// Starts the session of a tab on the relay on this Mac, and finds it again.
    private let launcher: any SessionLaunching

    /// Starts the session of a tab on another machine, and finds it again.
    private let remote: any RemoteSessionLaunching

    /// The tabs whose next connection is the person's Take Back (`takeBack`).
    private var takingBack: Set<WorkspaceTab.ID> = []

    /// - Parameters:
    ///   - launcher: What starts the session of a tab on the relay on this Mac.
    ///   - remote: What starts the session of a tab on another machine. Whoever
    ///     makes this says what: nothing here starts a session by default, on
    ///     this Mac or on a machine.
    init(launcher: any SessionLaunching, remote: any RemoteSessionLaunching) {
        self.launcher = launcher
        self.remote = remote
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

            keep(session, for: tab, on: .thisMac)
            session.start(in: directory)

            return
        }

        // Nothing on screen tells a tab on the relay from another, so the log does.
        let name = String(describing: tab)

        logger.notice("The shell of \(name, privacy: .public) runs in a session of its own")

        let launched = launch(for: tab, on: place)
        let session = TerminalSession(tab: tab, config: config, session: launched.session)

        keep(session, for: tab, on: place)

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

        keep(session, for: tab, on: place)

        // The tab's first view, painted by the session as it is now. A session that
        // is gone paints nothing: the tab reports the loss.
        session.reattach()
    }

    func attach(_ tab: WorkspaceTab.ID, socket: String?, config: Config, on machine: RemoteMachine) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, rejoining: remote.attach(socket, for: tab, on: machine, saying: catalogHello(for: tab)))

        keep(session, for: tab, on: .machine(machine))
        session.reattach()
    }

    /// Keeps a tab's session, and hands on what it reports, what its programs ask of
    /// the clipboard, and, for a tab on another machine, the images pasted into it,
    /// which go there.
    private func keep(_ session: TerminalSession, for tab: WorkspaceTab.ID, on place: SessionPlace) {
        session.onEvent = { [weak self] tab, event in
            self?.onEvent(tab, event)
        }

        session.onClipboardAsked = { [weak self] tab, ask in
            self?.onClipboardAsked(tab, ask)
        }

        if place != .thisMac {
            session.onImagesPasted = { [weak self] tab, trigger, key in
                self?.onImagesPasted(tab, trigger, key)
            }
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
        case .thisMac: launcher.rejoin(session, for: tab, saying: catalogHello(for: tab))
        case .machine(let machine): remote.rejoin(session, for: tab, on: machine)
        }
    }

    func takeBack(_ tab: WorkspaceTab.ID) {
        takingBack.insert(tab)
    }

    /// What the window of a catalog's tab says (this Mac's sessions are all the
    /// catalog's): it keeps another Zutto's window, but at the person's Take Back,
    /// once.
    private func catalogHello(for tab: WorkspaceTab.ID) -> WireHello {
        takingBack.remove(tab) != nil ? .thisZutto : .thisZuttoKeepingOthers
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
        let colors = config.windowColorsInEffect

        for session in sessions.values {
            session.apply(config, colorsInEffect: colors)
        }
    }
}
