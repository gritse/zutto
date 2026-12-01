//
//  WorkspacesStore.swift
//  Hangar
//

import Observation
import os

/// Holds the state of one window. Views read `state` and send actions; only the reducer
/// changes the state, and the store carries out the side effects the reducer returns.
@Observable
final class WorkspacesStore {
    private(set) var state = WorkspacesState()

    /// The actions that were sent while another one was being taken, in the order they came.
    @ObservationIgnored private var waiting: [WorkspacesAction] = []

    /// Whether an action is being taken right now.
    @ObservationIgnored private var isTaking = false

    private let sessions: any TerminalSessionManaging
    private let configLoader: any ConfigLoading
    private let layoutStore: any LayoutStoring
    private let layoutSaves: any LayoutSaveScheduling
    private let sounds: AttentionSounds
    private let closing: ClosingHandler
    private let ghosttyImporter: any GhosttyConfigImporting
    private let claudeSessions: ClaudeSessionTracker
    private let claudeImports: ClaudeImportLister
    private let layoutLogger = Logger(subsystem: "com.secfolder.Hangar", category: "Layout")
    private let ghosttyImportLogger = Logger(subsystem: "com.secfolder.Hangar", category: "GhosttyImport")

    /// Creating a store starts nothing: the window brings its workspaces back when it appears.
    ///
    /// - Parameters:
    ///   - sessions: What runs the terminals behind the tabs.
    ///   - configLoader: Where the settings are read from.
    ///   - layoutStore: Where the layout is kept between launches.
    ///   - layoutSaves: What decides when a layout that changed is saved.
    ///   - sounds: What plays the sound of a tab that asks for attention.
    ///   - closeQuestions: What asks the person before something that is still running
    ///     is closed.
    ///   - app: What quits the app, and takes the answer when the app asks whether it may.
    ///   - ghosttyImporter: What copies the person's Ghostty settings into Hangar's.
    ///   - claudeSessions: What tells which Claude Code session runs in a tab, and
    ///     which sessions run on the Mac.
    ///   - claudeSessionDelay: How long after Claude Code's last report its session is
    ///     asked for. Tests shorten it.
    ///
    /// None of the nine has a default, so that no test or preview starts a shell, reaches
    /// the person's real config or layout, makes a sound, shows an alert, quits the app,
    /// copies settings, or runs Claude Code by accident, and the app decides in one place
    /// what they are.
    init(
        sessions: any TerminalSessionManaging,
        configLoader: any ConfigLoading,
        layoutStore: any LayoutStoring,
        layoutSaves: any LayoutSaveScheduling,
        sounds: any SoundPlaying,
        closeQuestions: any CloseQuestionAsking,
        app: any AppTerminating,
        ghosttyImporter: any GhosttyConfigImporting,
        claudeSessions: any ClaudeSessionListing,
        claudeSessionDelay: Duration = ClaudeSessionTracker.usualDelay
    ) {
        self.sessions = sessions
        self.configLoader = configLoader
        self.layoutStore = layoutStore
        self.layoutSaves = layoutSaves
        self.sounds = AttentionSounds(player: sounds)
        closing = ClosingHandler(questions: closeQuestions, app: app, runningProcess: sessions.runningProcess(in:))
        self.ghosttyImporter = ghosttyImporter

        self.claudeSessions = ClaudeSessionTracker(
            listing: claudeSessions,
            foregroundProgram: sessions.foregroundProgram(in:),
            delay: claudeSessionDelay
        )

        claudeImports = ClaudeImportLister(listing: claudeSessions, foregroundProgram: sessions.foregroundProgram(in:))

        sessions.onEvent = { [weak self] tab, event in
            self?.send(.tabs(.terminal(tab, event), in: tab.workspace))
        }

        closing.onAction = { [weak self] action in
            self?.send(.closing(action))
        }

        self.claudeSessions.onAnswer = { [weak self] tab, action in
            self?.send(.tabs(action, in: tab.workspace))
        }

        claudeImports.onAnswer = { [weak self] action in
            self?.send(.claudeImport(action))
        }
    }

    /// The terminal of the selected tab, while its session is running.
    var selectedTerminal: HangarTerminalView? {
        guard let tab = state.selectedWorkspace?.selectedTab else {
            return nil
        }

        return sessions.terminal(for: tab)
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
    /// changed it. Changing the state in place would tell every view that reads it to
    /// draw again, even after an action that changed nothing, such as a report from a
    /// terminal that repeats the last one.
    private func take(_ action: WorkspacesAction) {
        var reduced = state
        let effects = workspacesReduce(state: &reduced, action: action)

        if reduced != state {
            state = reduced
        }

        for effect in effects {
            execute(effect)
        }
    }

    private func execute(_ effect: WorkspacesEffect) {
        switch effect {
        case .tabs(.startSession(let tab)):
            sessions.start(tab, config: state.config, directory: state.directory(of: tab))

        case .tabs(.endSession(let tab)):
            sessions.end(tab)
            sounds.forget(tab)
            claudeSessions.forget(tab)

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

        case .tabs(.search(.find(let text, let isCaseSensitive, let direction), let tab)):
            let matches = sessions.search(for: text, isCaseSensitive: isCaseSensitive, direction, in: tab)

            send(.tabs(.search(.matched(text: text, matches), in: tab), in: tab.workspace))

        case .tabs(.search(.clear, let tab)):
            sessions.clearSearch(in: tab)

        case .tabs(.search(.readSelection, let tab)):
            send(.tabs(.search(.selectionRead(sessions.selectedText(in: tab)), in: tab), in: tab.workspace))

        case .tabs(.showExitMessage(let tab, let code)):
            sessions.showExitMessage(in: tab, code: code)

        case .tabs(.checkDirectoryForNewTab(let tab)):
            send(.tabs(.newTabDirectoryChecked(sessions.currentDirectory(in: tab)), in: tab.workspace))

        case .closing(let effect):
            closing.execute(effect)

        case .loadLayout:
            loadLayout()

        case .scheduleLayoutSave:
            layoutSaves.schedule { [weak self] in
                self?.send(.layoutSaveDue)
            }

        case .cancelLayoutSave:
            layoutSaves.cancel()

        case .checkDirectories(let tabs):
            send(.directoriesChecked(directories(of: tabs)))

        case .saveLayout(let layout):
            save(layout)

        case .ghosttyImport(.check):
            send(.ghosttyImport(.checked(isAvailable: ghosttyImporter.isAvailable)))

        case .ghosttyImport(.rememberOffer):
            ghosttyImporter.rememberOffer()

        case .ghosttyImport(.copy):
            copyGhosttySettings()

        case .claudeImport(.list(let ownTabs)):
            claudeImports.list(ownTabs: ownTabs)

        case .claudeImport(.cancelListing):
            claudeImports.cancel()

        case .loadConfig(let isDark):
            send(.configLoaded(configLoader.load(isDark: isDark)))

        case .applyConfig(let config):
            sessions.apply(config)

        case .playSound(let sound, let tab):
            sounds.play(sound, for: tab)
        }
    }

    private func loadLayout() {
        do {
            let layout = try layoutStore.load()

            send(.layoutLoaded(layout))
        } catch {
            layoutLogger.error("\(error.message, privacy: .public)")

            // A layout that must be left alone stops the saving. A damaged one was
            // moved out of the way, so the window starts a new one and saves it.
            if case .inaccessible = error {
                send(.layoutLeftAlone(message: error.message))
            } else {
                send(.layoutLoadFailed(message: error.message))
            }
        }
    }

    private func save(_ layout: SavedLayout) {
        do {
            try layoutStore.save(layout)

            send(.layoutSaved)
        } catch {
            layoutLogger.error("\(error.message, privacy: .public)")
            send(.layoutSaveFailed(message: error.message))
        }
    }

    private func copyGhosttySettings() {
        do {
            try ghosttyImporter.copy()

            send(.ghosttyImport(.copied))
        } catch {
            ghosttyImportLogger.error("\(error.message, privacy: .public)")
            send(.ghosttyImport(.failed(message: error.message)))
        }
    }

    /// Where the shell of each tab is, for the tabs whose shell can tell.
    private func directories(of tabs: [WorkspaceTab.ID]) -> [WorkspaceTab.ID: String] {
        var directories: [WorkspaceTab.ID: String] = [:]

        for tab in tabs {
            directories[tab] = sessions.currentDirectory(in: tab)
        }

        return directories
    }
}
