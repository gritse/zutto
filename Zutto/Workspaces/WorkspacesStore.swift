//
//  WorkspacesStore.swift
//  Zutto
//

import AppKit
import Observation
import ZuttoRelay

/// Holds the state of one window. Views read it and send actions; only the reducer
/// changes the state, and the store carries out the side effects the reducer returns.
///
/// A view reads the part of the state it shows through a property that is observed on
/// its own, such as `workspaces`, `selectedWorkspace` or `config`: it draws again when
/// that part changes, and not when another does. Those properties are in the extensions
/// of the store, each made with `observed(_:as:)`.
@Observable
final class WorkspacesStore {
    /// The state of the window as a whole, for whoever is not a view: a test, the app
    /// delegate, the closure of a button. A view that read it in its body would draw
    /// again on every change to any of it.
    var state: WorkspacesState {
        access(keyPath: \.state)

        return current
    }

    /// The state itself. It is read through `state`, or part by part through `observed`.
    @ObservationIgnored private var current = WorkspacesState()

    /// For every part of the state a property is observed for: tells whoever read the
    /// property, when the part differs between the state before and after an action.
    @ObservationIgnored private var tellers: [[AnyKeyPath]: (WorkspacesState, WorkspacesState) -> Void] = [:]

    /// The actions that were sent while another one was being taken, in the order they came.
    @ObservationIgnored private var waiting: [WorkspacesAction] = []

    /// Whether an action is being taken right now.
    @ObservationIgnored private var isTaking = false

    private let sessions: any TerminalSessionManaging
    private let configLoader: any ConfigLoading
    private let layout: LayoutHandler
    private let search: SearchHandler
    private let sounds: AttentionSounds
    private let closing: ClosingHandler
    private let ghosttyImport: GhosttyImportHandler
    private let claudeSkill: ClaudeSkillHandler

    /// Where Zutto's skill for Claude Code goes, as the offer names it.
    let claudeSkillFolder: String
    private let remotes: RemotesHandler
    private let recentDirectories: RecentDirectoriesHandler
    private let presence: PresenceHandler
    private let daemon: DaemonHandler
    private let catalogs: CatalogHandlers

    /// Makes the connection to the agent of a machine in the list.
    private let remoteAgents: (RemoteMachine) -> any AgentConnecting

    /// The tabs that attach again a moment from now.
    private let reattaching: TabReattaching
    private let imagePaste: ImagePasteHandler
    private let clipboard: ClipboardHandler
    private let claudeSessions: ClaudeSessionTracker
    private let claudeImports: ClaudeImportLister
    private let updates: UpdatesHandler
    private let settings: SettingsHandler

    /// Creating a store starts nothing: the window brings its workspaces back when it appears.
    ///
    /// - Parameters:
    ///   - sessions: What runs the terminals behind the tabs.
    ///   - configLoader: Where the settings are read from.
    ///   - layoutStore: Where the layout is kept between launches.
    ///   - layoutSaves: What decides when a layout that changed is saved.
    ///   - recentDirectories: Where the directories the person worked in lately are
    ///     kept between launches.
    ///   - presence: What tells whether somebody is at this Mac.
    ///   - sounds: What plays the sound of a tab that asks for attention.
    ///   - closeQuestions: What asks the person before something that is still running
    ///     is closed.
    ///   - app: What quits the app, and takes the answer when the app asks whether it may.
    ///   - ghosttyImporter: What copies the person's Ghostty settings into Zutto's.
    ///   - claudeSkillInstaller: What writes Zutto's skill for Claude Code, and finds
    ///     `claude`.
    ///   - zuttoHome: The folder `ZUTTO_HOME` names for this launch, or `nil`: the
    ///     tab for Claude Code names it, as an agent's shell does not have it.
    ///   - claudeSessions: What tells which Claude Code session runs in a tab, and
    ///     which sessions run on the Mac.
    ///   - remoteMachinesLoader: What reads the remote machines the person listed.
    ///   - remoteConnections: What keeps the shared connection to each machine, which
    ///     the sessions on it ride.
    ///   - daemon: What says whether Zutto's daemon, which keeps this Mac's catalog,
    ///     can be used.
    ///   - daemonCleanup: What takes away the copies of Zutto Agent that are of no
    ///     use any more.
    ///   - agent: The connection to the agent that keeps this Mac's catalog.
    ///   - remoteAgents: Makes the connection to the agent of a machine in the list.
    ///   - updates: What looks for a new version of the app and installs it.
    ///   - catalogTimes: How long and how often the agent is tried. Tests shorten it.
    ///   - reattachWait: How long a tab waits before it attaches again to a holder
    ///     that did not listen yet. Tests shorten it.
    ///   - retryTiming: What the window's retries and the time in a directory wait on,
    ///     and what says this Mac woke. Tests play it.
    ///   - claudeSessionDelay: How long after Claude Code's last report its session is
    ///     asked for. Tests shorten it.
    ///   - searchDelay: How long after the last keystroke in a find bar the terminal is
    ///     searched. With `nil` it is searched at once, as tests want it.
    ///   - imagePasteNoteDuration: How long a note about pasted images stays over a
    ///     tab's terminal. Tests shorten it.
    ///   - settingsPause: How long after the last step of a slider in the settings window
    ///     the config is written. With `nil` it is written at once, as tests want it.
    ///   - systemChoices: The Mac's fonts and sounds, listed only as the settings window
    ///     comes to the front.
    ///   - clipboard: The clipboard a program in a tab reads and writes, as the
    ///     person allows it. Tests give one of their own.
    ///
    /// None of the eighteen services, from `sessions` to `updates`, has a default, so
    /// that no test or preview starts a shell, reaches the person's real config or
    /// layout, makes a sound, shows an alert, quits the app, copies settings, runs
    /// Claude Code, reads the person's list of machines, connects to one, asks the
    /// system about a launch agent or an agent, or looks for a new version by
    /// accident, and the app decides in one place what they are. The parameters after
    /// them are timings and the clipboard, whose defaults are the app's; the clipboard
    /// is read or written only when a program in a tab asks, and a test that has one
    /// ask gives its own.
    init(
        sessions: any TerminalSessionManaging,
        configLoader: any ConfigLoading,
        layoutStore: any LayoutStoring,
        layoutSaves: any LayoutSaveScheduling,
        recentDirectories: any RecentDirectoriesStoring,
        presence: any UserPresence,
        sounds: any SoundPlaying,
        closeQuestions: any CloseQuestionAsking,
        app: any AppTerminating,
        ghosttyImporter: any GhosttyConfigImporting,
        claudeSkillInstaller: any ClaudeSkillInstalling,
        zuttoHome: String?,
        claudeSessions: any ClaudeSessionListing,
        remoteMachinesLoader: any RemoteMachinesLoading,
        remoteConnections: any RemoteConnecting,
        daemon: any DaemonWatching,
        daemonCleanup: any DaemonCleaning,
        agent: any AgentConnecting,
        remoteAgents: @escaping (RemoteMachine) -> any AgentConnecting,
        updates: any AppUpdating,
        catalogTimes: CatalogHandler.Times = CatalogHandler.Times(),
        reattachWait: Duration = TabReattaching.usualWait,
        retryTiming: any RetryTiming = SystemRetryTiming(),
        claudeSessionDelay: Duration = ClaudeSessionTracker.usualDelay,
        searchDelay: Duration? = SearchHandler.usualDelay,
        imagePasteNoteDuration: Duration = ImagePasteHandler.usualNoteDuration,
        settingsPause: Duration? = SettingsHandler.usualPause,
        systemChoices: SystemChoices = .live,
        clipboard: NSPasteboard = .general
    ) {
        self.sessions = sessions
        self.configLoader = configLoader
        layout = LayoutHandler(store: layoutStore, saves: layoutSaves, currentDirectory: sessions.currentDirectory(in:))
        search = SearchHandler(sessions: sessions, delay: searchDelay)
        self.sounds = AttentionSounds(player: sounds)
        closing = ClosingHandler(questions: closeQuestions, app: app, runningProcess: sessions.runningProcess(in:))
        ghosttyImport = GhosttyImportHandler(importer: ghosttyImporter)

        claudeSkill = ClaudeSkillHandler(
            installer: claudeSkillInstaller,
            configFile: configLoader.fileToEdit,
            zuttoHome: zuttoHome
        )
        claudeSkillFolder = claudeSkillInstaller.skillFolder
        remotes = RemotesHandler(loader: remoteMachinesLoader, connections: remoteConnections, enter: sessions.enter(_:in:))
        self.recentDirectories = RecentDirectoriesHandler(store: recentDirectories, timing: retryTiming)
        self.presence = PresenceHandler(presence: presence, timing: retryTiming)
        self.daemon = DaemonHandler(watcher: daemon, cleanup: daemonCleanup)
        imagePaste = ImagePasteHandler(
            connections: remoteConnections,
            paste: sessions.paste(_:in:),
            type: sessions.type(_:in:),
            noteDuration: imagePasteNoteDuration
        )
        self.clipboard = ClipboardHandler(
            type: sessions.type(_:in:),
            focus: sessions.focus(_:),
            foreground: sessions.terminalForeground(in:),
            pasteboard: clipboard
        )
        catalogs = CatalogHandlers(agent: agent, build: .ofThisApp, timing: retryTiming, times: catalogTimes, remoteTimes: .listedMachine)
        self.remoteAgents = remoteAgents
        reattaching = TabReattaching(timing: retryTiming, wait: reattachWait)

        self.claudeSessions = ClaudeSessionTracker(
            listing: claudeSessions,
            foregroundProgram: sessions.foregroundProgram(in:),
            delay: claudeSessionDelay
        )

        claudeImports = ClaudeImportLister(listing: claudeSessions, foregroundProgram: sessions.foregroundProgram(in:))
        self.updates = UpdatesHandler(updater: updates)
        settings = SettingsHandler(loader: configLoader, sounds: sounds, system: systemChoices, pause: settingsPause)

        sessions.onEvent = { [weak self] tab, event in
            self?.send(.tabs(.terminal(tab, event), in: tab.workspace))
        }

        closing.onAction = { [weak self] action in
            self?.send(.closing(action))
        }

        layout.onAction = { [weak self] action in
            self?.send(.layout(action))
        }

        ghosttyImport.onAction = { [weak self] action in
            self?.send(.ghosttyImport(action))
        }

        claudeSkill.onAction = { [weak self] action in
            self?.send(.claudeSkill(action))
        }

        remotes.onAction = { [weak self] action in
            self?.send(.remotes(action))
        }

        self.recentDirectories.onAction = { [weak self] action in
            self?.send(.recentDirectories(action))
        }

        self.presence.onAction = { [weak self] action in
            self?.send(.presence(action))
        }

        self.daemon.onAction = { [weak self] action in
            self?.send(.daemon(action))
        }

        catalogs.onAction = { [weak self] action in
            self?.send(.catalog(action))
        }

        reattaching.onDue = { [weak self] tab in
            self?.send(.reattachDue(tab))
        }

        sessions.onImagesPasted = { [weak self] tab, trigger, origin in
            self?.send(.imagePaste(.pasted(tab, trigger, from: origin)))
        }

        imagePaste.onAction = { [weak self] action in
            self?.send(.imagePaste(action))
        }

        sessions.onClipboardAsked = { [weak self] tab, ask in
            self?.clipboard.asked(ask, in: tab)
        }

        // Asked when a view lands in the window, which is after `send` returned: the
        // state is current then.
        sessions.focusedTab = { [weak self] in
            self?.state.focusedTab
        }

        self.clipboard.onAction = { [weak self] action in
            self?.send(.clipboard(action))
        }

        search.onAction = { [weak self] action, tab in
            self?.send(.tabs(.search(action, in: tab), in: tab.workspace))
        }

        self.claudeSessions.onAnswer = { [weak self] tab, action in
            self?.send(.tabs(action, in: tab.workspace))
        }

        claudeImports.onAnswer = { [weak self] action in
            self?.send(.claudeImport(action))
        }

        self.updates.onAction = { [weak self] action in
            self?.send(.updates(action))
        }

        settings.onAction = { [weak self] action in
            self?.send(.settings(action))
        }
    }

    /// The terminal of a pane, while its session is running.
    ///
    /// The sessions are not observed, so a view is told of a new one only through
    /// what it reads of the state: the view that asks reads the selected workspace
    /// (`selectedWorkspace`, whose tabs say when a terminal changes), and that is
    /// enough. A tab's session starts as an effect of the action that adds the tab,
    /// and the effects are done when `send` returns, which is before a view that was
    /// told draws again. A tab on the relay gets another terminal, or loses the one it
    /// has, when its session reports so. The report changes the tab in the state
    /// (`TabRelay`), and the session has changed the terminal before it reports.
    func terminal(for tab: WorkspaceTab.ID) -> (any TabTerminal)? {
        sessions.terminal(for: tab)
    }

    /// Whether every question the window asked Claude Code, about the session of a tab
    /// or about the sessions that run elsewhere, has been answered or dropped, and the
    /// answers taken. A test waits for this where it
    /// would otherwise wait for an amount of time. No view reads it.
    var hasNoClaudeQuestionOnItsWay: Bool {
        claudeSessions.isIdle && claudeImports.isIdle
    }

    /// Reads a part of the state for a property that is observed on its own. Whoever
    /// reads the property, as a view does in its body, is told when that part changes,
    /// and is not told when anything else in the state does.
    ///
    /// - Parameters:
    ///   - part: The part of the state the property is made of.
    ///   - property: The property that is being read, which is what the reader is
    ///     told about.
    func observed<Part: Equatable, Property>(
        _ part: KeyPath<WorkspacesState, Part>,
        as property: KeyPath<WorkspacesStore, Property>
    ) -> Part {
        // Remembered on the first read, so that no property can be left out of the telling.
        if tellers[[property, part]] == nil {
            tellers[[property, part]] = { [unowned self] old, new in
                if old[keyPath: part] != new[keyPath: part] {
                    withMutation(keyPath: property) {}
                }
            }
        }

        access(keyPath: property)

        return current[keyPath: part]
    }

    /// Takes an action: runs the reducer, then carries out the effects it returned.
    ///
    /// One action is taken at a time. An effect that sends an action, as one that has
    /// its answer at once does, does not start it in the middle of the effects it is one
    /// of: the action waits its turn, and is taken when those effects are done. All of
    /// them are taken before `send` returns to whoever sent the first, so the new state
    /// is readable right away, with everything the effects answered at once.
    ///
    /// An effect must therefore return without waiting for an action: what blocks, such
    /// as asking the app to quit, starts from the run loop.
    func send(_ action: WorkspacesAction) {
        waiting.append(action)

        guard !isTaking else {
            return
        }

        isTaking = true

        defer {
            isTaking = false
        }

        while !waiting.isEmpty {
            take(waiting.removeFirst())
        }
    }

    /// Runs the reducer for one action and carries out its effects.
    ///
    /// The reducer works on a copy, and the state is replaced only when the action
    /// changed it, so that an action that changed nothing, such as a report from a
    /// terminal that repeats the last one, tells nobody. After one that did, whoever
    /// read the state as a whole is told, and of the properties that are observed on
    /// their own, the readers of those whose part of the state changed.
    private func take(_ action: WorkspacesAction) {
        let old = current
        var reduced = old
        let effects = workspacesReduce(state: &reduced, action: action)

        if reduced != old {
            withMutation(keyPath: \.state) {
                current = reduced
            }

            for tell in tellers.values {
                tell(old, reduced)
            }
        }

        for effect in effects {
            execute(effect)
        }
    }

    /// Opens the config for editing, which takes a moment, and has the window say why
    /// when it cannot.
    private func openConfigForEditing() {
        let loader = configLoader

        Task { [weak self] in
            do throws(ConfigFileError) {
                try await loader.openForEditing()
            } catch {
                self?.send(.config(.openFailed(message: error.message)))
            }
        }
    }

    private func execute(_ effect: WorkspacesEffect) {
        switch effect {
        case .tabs(.startSession(let tab, let shell)):
            sessions.start(tab, shell: shell, config: state.config, directory: state.directory(of: tab))

        case .tabs(.attachSession(let tab, let socket, let machine)):
            sessions.attach(tab, socket: socket, config: state.config, on: machine)

        case .tabs(.rejoinSession(let tab, let session, .thisMac)):
            sessions.rejoin(tab, session: session, config: state.config)

        // The reducer makes a machine's an `attachSession` (`attachingOnMachines`).
        case .tabs(.rejoinSession(_, _, .machine)):
            break

        case .tabs(.takeBack(let tab)):
            sessions.takeBack(tab)

        case .tabs(.endSessionNow(let tab, let session)):
            sessions.endNow(tab, session: session)

        case .tabs(.letGoOfSession(let tab)):
            imagePaste.cancel(tab)
            sessions.letGo(tab)
            sounds.forget(tab)
            claudeSessions.forget(tab)

        case .tabs(.endSession(let tab)):
            imagePaste.cancel(tab)
            sessions.end(tab)
            sounds.forget(tab)
            claudeSessions.forget(tab)

        case .tabs(.moveSession(let tab, let newTab)):
            imagePaste.cancel(tab)
            sessions.move(tab, to: newTab)
            sounds.forget(tab)
            claudeSessions.move(tab, to: newTab)

        case .tabs(.findClaudeSession(let tab, let known)):
            claudeSessions.find(in: tab, known: known)

        case .tabs(.checkClaudeSession(let tab, let session)):
            claudeSessions.check(session, of: tab)

        case .tabs(.enterCommand(let tab, let command)):
            sessions.enter(command, in: tab)

        case .tabs(.focusTerminal(let tab)):
            sessions.focus(tab)

        case .tabs(.clearScreen(let tab)):
            sessions.clear(tab)

        case .tabs(.showContextMenu(let tab)):
            sessions.showContextMenu(of: tab)

        case .tabs(.search(let effect, let tab)):
            search.execute(effect, in: tab)

        case .tabs(.showExitMessage(let tab, let code)):
            sessions.showExitMessage(in: tab, code: code)

        case .tabs(.attachTerminal(let tab)):
            sessions.reattach(tab)

        case .tabs(.detachTerminal(let tab)):
            sessions.detach(tab)

        case .tabs(.reattachLater(let tab)):
            reattaching.reattachLater(tab)

        case .tabs(.refuseTyping(let tab)):
            sessions.refuseTyping(in: tab)

        case .tabs(.takeTyping(let tab)):
            sessions.takeTyping(in: tab)

        case .tabs(.checkDirectoryForNewTab(let tab)):
            send(.tabs(.newTabDirectoryChecked(sessions.currentDirectory(in: tab)), in: tab.workspace))

        case .checkDirectoryForNewWorkspace(let tab):
            send(.newWorkspaceDirectoryChecked(sessions.currentDirectory(in: tab), of: tab))

        case .closing(let effect):
            closing.execute(effect)

        case .layout(let effect):
            layout.execute(effect)

        case .ghosttyImport(let effect):
            ghosttyImport.execute(effect)

        case .claudeSkill(let effect):
            claudeSkill.execute(effect)

        case .claudeImport(.list(let ownTabs)):
            claudeImports.list(ownTabs: ownTabs)

        case .claudeImport(.cancelListing):
            claudeImports.cancel()

        case .claudeImport(.expireOffer(let wait)):
            claudeImports.expireOffer(after: wait)

        case .config(.load(let isDark)):
            send(.config(.loaded(configLoader.load(isDark: isDark))))

        case .config(.open):
            openConfigForEditing()

        case .config(.apply(let config)):
            sessions.apply(config)
            send(.colorsApplied(config.windowColorsInEffect))

        case .settings(let effect):
            settings.execute(effect)

        case .remotes(let effect):
            remotes.execute(effect)

        case .recentDirectories(let effect):
            recentDirectories.execute(effect)

        case .presence(let effect):
            presence.execute(effect)

        case .daemon(let effect):
            daemon.execute(effect)

        case .catalog(let effect):
            // The machine as the list has it now: one it does not have is connected to
            // no more.
            catalogs.execute(effect) {
                effect.machine.remoteName.flatMap(state.remotes.machine(named:)).map(remoteAgents)
            }

        case .imagePaste(let effect):
            imagePaste.execute(effect)

        case .clipboard(let effect):
            clipboard.execute(effect)

        case .updates(let effect):
            updates.execute(effect)

        case .playSound(let sound, let tab):
            sounds.play(sound, for: tab)
        }
    }
}
