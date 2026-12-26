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
/// A session is on this Mac, started and found by its launcher, or a catalog's on
/// another machine, attached to by its holder's socket there. Everything after that is
/// the same: the tab is handed a session side, and speaks the protocol to it.
final class TerminalSessions: TerminalSessionManaging {
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Terminal")

    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    var onImagesPasted: (WorkspaceTab.ID, ImagePasteTrigger, ImagePasteOrigin) -> Void = { _, _, _ in }

    var onClipboardAsked: (WorkspaceTab.ID, ClipboardAsk) -> Void = { _, _ in }

    var focusedTab: () -> WorkspaceTab.ID? = { nil }

    /// The session of each tab that has one. What is asked of a running session is
    /// in `TerminalSessions+Asking.swift`, which is why this is not private.
    private(set) var sessions: [WorkspaceTab.ID: TerminalSession] = [:]

    /// Starts the session of a tab on the relay on this Mac, and finds it again.
    private let launcher: any SessionLaunching

    /// Attaches a tab of another machine's catalog to its session there.
    private let remote: any RemoteSessionLaunching

    /// Where the scripts of the shell integration are written for the old view's shells.
    private let shellScriptsFolder: String?

    /// The tabs whose next connection is the person's Take Back (`takeBack`).
    private var takingBack: Set<WorkspaceTab.ID> = []

    /// - Parameters:
    ///   - launcher: What starts the session of a tab on the relay on this Mac.
    ///   - remote: What attaches a tab of another machine's catalog to its session.
    ///     Whoever makes this says what: nothing here starts a session by default.
    /// - Parameter shellScriptsFolder: The folder the scripts of the shell integration
    ///   are written under for the shells the tabs' own views run (the old view), or
    ///   `nil` for none, as in a test that hands in no folder of its own.
    init(launcher: any SessionLaunching, remote: any RemoteSessionLaunching, shellScriptsFolder: String? = nil) {
        self.launcher = launcher
        self.remote = remote
        self.shellScriptsFolder = shellScriptsFolder
    }

    func start(_ tab: WorkspaceTab.ID, shell: TabShellKind, config: Config, directory: String?) {
        guard sessions[tab] == nil else {
            return
        }

        // A tab whose view runs its shell has no session.
        guard shell == .relayed else {
            let session = TerminalSession(tab: tab, config: config)

            session.shellScriptsFolder = shellScriptsFolder

            keep(session, for: tab)
            session.start(in: directory)

            return
        }

        // Nothing on screen tells a tab on the relay from another, so the log does.
        let name = String(describing: tab)

        logger.notice("The shell of \(name, privacy: .public) runs in a session of its own")

        let launched = launcher.launch(for: tab)
        let session = TerminalSession(tab: tab, config: config, session: launched.session)

        keep(session, for: tab)

        // The tab keeps which session it is, in its state and between launches.
        // Said before the shell starts, and whether or not the session can be
        // started: the tab is on the relay.
        onEvent(tab, .sessionStarted(launched.id))

        session.start(in: directory)
    }

    func rejoin(_ tab: WorkspaceTab.ID, session id: SessionID, config: Config) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, rejoining: launcher.rejoin(id, for: tab, saying: catalogHello(for: tab)))

        keep(session, for: tab)

        // The tab's first view, painted by the session as it is now. A session that
        // is gone paints nothing: the tab reports the loss.
        session.reattach()
    }

    func attach(_ tab: WorkspaceTab.ID, socket: String?, config: Config, on machine: RemoteMachine) {
        guard sessions[tab] == nil else {
            return
        }

        let session = TerminalSession(tab: tab, config: config, rejoining: remote.attach(socket, for: tab, on: machine, takingBack: isTakingBack(tab)))

        keep(session, for: tab, sendingImages: true)
        session.reattach()
    }

    /// Keeps a tab's session, and hands on what it reports, what its programs ask of
    /// the clipboard, and, for a tab on another machine (`sendingImages`), the images
    /// pasted into it, which go there.
    private func keep(_ session: TerminalSession, for tab: WorkspaceTab.ID, sendingImages: Bool = false) {
        session.onEvent = { [weak self] tab, event in
            self?.onEvent(tab, event)
        }

        session.onClipboardAsked = { [weak self] tab, ask in
            self?.onClipboardAsked(tab, ask)
        }

        session.focusedTab = { [weak self] in
            self?.focusedTab()
        }

        if sendingImages {
            session.onImagesPasted = { [weak self] tab, trigger, origin in
                self?.onImagesPasted(tab, trigger, origin)
            }
        }

        sessions[tab] = session
    }

    func end(_ tab: WorkspaceTab.ID) {
        sessions.removeValue(forKey: tab)?.end()
    }

    func endNow(_ tab: WorkspaceTab.ID, session: SessionID) {
        launcher.end(session)
    }

    func takeBack(_ tab: WorkspaceTab.ID) {
        takingBack.insert(tab)
    }

    /// Whether the window of a catalog's tab takes its session from another Zutto's
    /// window: only at the person's Take Back, once.
    private func isTakingBack(_ tab: WorkspaceTab.ID) -> Bool {
        takingBack.remove(tab) != nil
    }

    /// What the window of a catalog's tab on this Mac says (this Mac's sessions are
    /// all the catalog's): it keeps another Zutto's window, but at the person's Take
    /// Back, once.
    private func catalogHello(for tab: WorkspaceTab.ID) -> WireHello {
        isTakingBack(tab) ? .thisZutto : .thisZuttoKeepingOthers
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
