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

    /// Asks the app to quit. Set by the app delegate.
    @ObservationIgnored var quit: () -> Void = {}

    /// Tells the app, which is waiting for the person's answer to "Quit Hangar?",
    /// whether it quits. Set by the app delegate.
    @ObservationIgnored var answerQuit: (Bool) -> Void = { _ in }

    private let sessions: any TerminalSessionManaging
    private let configLoader: any ConfigLoading
    private let layoutStore: any LayoutStoring
    private let layoutSaves: any LayoutSaveScheduling
    private let sounds: AttentionSounds
    private let closeQuestions: any CloseQuestionAsking
    private let ghosttyImporter: any GhosttyConfigImporting
    private let claudeSessions: ClaudeSessionTracker
    private let claudeListing: any ClaudeSessionListing
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Layout")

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
    ///   - ghosttyImporter: What copies the person's Ghostty settings into Hangar's.
    ///   - claudeSessions: What tells which Claude Code session runs in a tab.
    ///   - claudeSessionDelay: How long after Claude Code's last report its session is
    ///     asked for. Tests shorten it.
    ///
    /// None of the eight has a default, so that no test or preview starts a shell, reaches
    /// the person's real config or layout, makes a sound, shows an alert, copies settings, or
    /// runs Claude Code by accident, and the app decides in one place what they are.
    init(
        sessions: any TerminalSessionManaging,
        configLoader: any ConfigLoading,
        layoutStore: any LayoutStoring,
        layoutSaves: any LayoutSaveScheduling,
        sounds: any SoundPlaying,
        closeQuestions: any CloseQuestionAsking,
        ghosttyImporter: any GhosttyConfigImporting,
        claudeSessions: any ClaudeSessionListing,
        claudeSessionDelay: Duration = ClaudeSessionTracker.usualDelay
    ) {
        self.sessions = sessions
        self.configLoader = configLoader
        self.layoutStore = layoutStore
        self.layoutSaves = layoutSaves
        self.sounds = AttentionSounds(player: sounds)
        self.closeQuestions = closeQuestions
        self.ghosttyImporter = ghosttyImporter

        claudeListing = claudeSessions

        self.claudeSessions = ClaudeSessionTracker(
            listing: claudeSessions,
            foregroundProgram: sessions.foregroundProgram(in:),
            delay: claudeSessionDelay
        )

        sessions.onEvent = { [weak self] tab, event in
            self?.send(.tabs(.terminal(tab, event), in: tab.workspace))
        }

        closeQuestions.onAnswer = { [weak self] shouldClose in
            self?.send(shouldClose ? .confirmClose : .cancelClose)
        }

        self.claudeSessions.onAnswer = { [weak self] tab, action in
            self?.send(.tabs(action, in: tab.workspace))
        }
    }

    /// The terminal of the selected tab, while its session is running.
    var selectedTerminal: HangarTerminalView? {
        guard let tab = state.selectedWorkspace?.selectedTab else {
            return nil
        }

        return sessions.terminal(for: tab)
    }

    /// Answers the window, which is about to close: it may, once the app is quitting.
    /// Until then the request to close it becomes a request to quit, which asks first
    /// when something is still running, and the window stays.
    func windowShouldClose() -> Bool {
        guard !state.isQuitting else {
            return true
        }

        send(.requestCloseWindow)

        return false
    }

    /// Runs the reducer before returning, so the new state is readable right away,
    /// and then carries out the effects it returned.
    func send(_ action: WorkspacesAction) {
        let effects = workspacesReduce(state: &state, action: action)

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

        case .tabs(.checkRunningProcess(let tab)):
            checkRunningProcesses(.tab(tab), tabs: [tab])

        case .tabs(.checkRunningProcesses(let tabs, let kept)):
            checkRunningProcesses(.tabs(tabs, keeping: kept), tabs: tabs)

        case .tabs(.focusTerminal(let tab)):
            sessions.focus(tab)

        case .tabs(.clearScreen(let tab)):
            sessions.clear(tab)

        case .tabs(.search(let tab, let text, let isCaseSensitive, let direction)):
            let matches = sessions.search(for: text, isCaseSensitive: isCaseSensitive, direction, in: tab)

            send(.tabs(.searchMatched(tab, text: text, matches), in: tab.workspace))

        case .tabs(.clearSearch(let tab)):
            sessions.clearSearch(in: tab)

        case .tabs(.readSelection(let tab)):
            send(.tabs(.selectionRead(tab, sessions.selectedText(in: tab)), in: tab.workspace))

        case .tabs(.showExitMessage(let tab, let code)):
            sessions.showExitMessage(in: tab, code: code)

        case .tabs(.checkDirectoryForNewTab(let tab)):
            send(.tabs(.newTabDirectoryChecked(sessions.currentDirectory(in: tab)), in: tab.workspace))

        case .checkRunningProcesses(let target, let tabs):
            checkRunningProcesses(target, tabs: tabs)

        case .quit:
            quit()

        case .askToClose(let confirmation):
            closeQuestions.ask(confirmation)

        case .withdrawCloseQuestion:
            closeQuestions.withdraw()

        case .answerQuit(let shouldQuit):
            answerQuit(shouldQuit)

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

        case .claudeImport(.list):
            listClaudeSessions(isFirstLaunch: false)

        case .claudeImport(.listForFirstLaunch):
            listClaudeSessions(isFirstLaunch: true)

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
            logger.error("\(error.message, privacy: .public)")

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
            logger.error("\(error.message, privacy: .public)")
            send(.layoutSaveFailed(message: error.message))
        }
    }

    private func copyGhosttySettings() {
        do {
            try ghosttyImporter.copy()

            send(.ghosttyImport(.copied))
        } catch {
            logger.error("\(error.message, privacy: .public)")
            send(.ghosttyImport(.failed(message: error.message)))
        }
    }

    /// Asks Claude Code which sessions run on the Mac and reports them with the processes
    /// of Hangar's own tabs, so that what is in Hangar already can be told apart. On the
    /// first launch nobody asked for the list, so a failure is logged and not shown.
    private func listClaudeSessions(isFirstLaunch: Bool) {
        Task {
            do throws(ClaudeSessionError) {
                var running = try await claudeListing.runningSessions()

                // A session that never got a prompt cannot be resumed.
                for index in running.indices {
                    running[index].hasConversation = await claudeListing.canResume(ClaudeSession(id: running[index].id))
                }

                let ownProcesses = Set(state.allTabs.compactMap { sessions.foregroundProgram(in: $0.id)?.pid })

                send(.claudeImport(isFirstLaunch
                    ? .firstLaunchListed(running, ownProcesses: ownProcesses)
                    : .listed(running, ownProcesses: ownProcesses)))
            } catch {
                logger.error("\(error.message, privacy: .public)")

                if !isFirstLaunch {
                    send(.claudeImport(.listFailed(message: error.message)))
                }
            }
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

    private func checkRunningProcesses(_ target: CloseTarget, tabs: [WorkspaceTab.ID]) {
        let processNames = tabs.compactMap { sessions.runningProcess(in: $0) }

        send(.runningProcessesChecked(target: target, processNames: processNames))
    }
}
