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

    /// Quits the app. Set by the app delegate.
    @ObservationIgnored var quit: () -> Void = {}

    private let sessions: any TerminalSessionManaging
    private let configLoader: any ConfigLoading
    private let layoutStore: any LayoutStoring
    private let sounds: any SoundPlaying
    private let claudeSessions: any ClaudeSessionListing
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Layout")
    private let soundLogger = Logger(subsystem: "com.secfolder.Hangar", category: "Sound")
    private let claudeLogger = Logger(subsystem: "com.secfolder.Hangar", category: "ClaudeCode")

    /// How long after Claude Code's last report its session is asked for. Claude Code
    /// lists a session, or its new id after `/clear`, up to about a second after it
    /// reports, and reports that follow each other end in one question.
    @ObservationIgnored private let sessionQuestions: Debouncer<WorkspaceTab.ID>

    /// How long to wait before asking again for a session Claude Code did not list yet.
    private let sessionQuestionDelay: Duration

    /// How many times a session that is not listed is asked for before giving up.
    private static let sessionQuestionAttempts = 3

    /// The question about each tab's session that is on its way. A tab has one at a
    /// time: a newer report ends the one before it, so that an old answer cannot come
    /// in after a new one.
    @ObservationIgnored private var sessionLookups: [WorkspaceTab.ID: Task<Void, Never>] = [:]

    /// How long a tab that was just heard stays quiet. What a terminal prints decides when
    /// a tab asks, so output that asks over and over, such as a log printed again, must
    /// not turn into a stream of sounds.
    private static let quietTimeAfterSound = Duration.seconds(2)

    @ObservationIgnored private var soundThrottle = Throttle<WorkspaceTab.ID>(interval: quietTimeAfterSound)

    /// Creating a store starts nothing: the window brings its workspaces back when it appears.
    ///
    /// - Parameters:
    ///   - configLoader: Where the settings are read from.
    ///   - layoutStore: Where the layout is kept between launches.
    ///   - sounds: What plays the sound of a tab that asks for attention.
    ///   - claudeSessions: What tells which Claude Code session runs in a tab.
    ///   - claudeSessionDelay: How long after Claude Code's last report its session is
    ///     asked for. Tests shorten it.
    ///
    /// None of the four has a default, so that no test or preview reaches the person's
    /// real config or layout, makes a sound, or runs Claude Code by accident, and the app
    /// decides in one place what they are.
    init(
        sessions: any TerminalSessionManaging = TerminalSessions(),
        configLoader: any ConfigLoading,
        layoutStore: any LayoutStoring,
        sounds: any SoundPlaying,
        claudeSessions: any ClaudeSessionListing,
        claudeSessionDelay: Duration = .milliseconds(1500)
    ) {
        self.sessions = sessions
        self.configLoader = configLoader
        self.layoutStore = layoutStore
        self.sounds = sounds
        self.claudeSessions = claudeSessions
        self.sessionQuestions = Debouncer(delay: claudeSessionDelay)
        self.sessionQuestionDelay = claudeSessionDelay

        sessions.onEvent = { [weak self] tab, event in
            self?.send(.tabs(.terminal(tab, event), in: tab.workspace))
        }
    }

    /// The terminal of the selected tab, while its session is running.
    var selectedTerminal: HangarTerminalView? {
        guard let tab = state.selectedWorkspace?.selectedTab else {
            return nil
        }

        return sessions.terminal(for: tab)
    }

    /// The names of the processes running anywhere in this window, for the app to ask
    /// about before it quits.
    var runningProcessNames: [String] {
        runningProcessNames(in: state.allTabs.map(\.id))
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
            soundThrottle.forget(tab)
            sessionQuestions.cancel(tab)
            sessionLookups.removeValue(forKey: tab)?.cancel()

        case .tabs(.findClaudeSession(let tab)):
            findClaudeSessionSoon(in: tab)

        case .tabs(.checkClaudeSession(let tab, let session)):
            checkClaudeSession(session, of: tab)

        case .tabs(.enterCommand(let tab, let command)):
            sessions.enter(command, in: tab)

        case .tabs(.checkRunningProcess(let tab)):
            checkRunningProcesses(.tab(tab), tabs: [tab])

        case .tabs(.focusTerminal(let tab)):
            sessions.focus(tab)

        case .tabs(.clearScreen(let tab)):
            sessions.clear(tab)

        case .tabs(.showExitMessage(let tab, let code)):
            sessions.showExitMessage(in: tab, code: code)

        case .tabs(.checkDirectoryForNewTab(let tab)):
            send(.tabs(.newTabDirectoryChecked(sessions.currentDirectory(in: tab)), in: tab.workspace))

        case .checkRunningProcesses(let target, let tabs):
            checkRunningProcesses(target, tabs: tabs)

        case .quit:
            quit()

        case .loadLayout:
            loadLayout()

        case .checkDirectories(let tabs):
            send(.directoriesChecked(directories(of: tabs)))

        case .saveLayout(let layout):
            save(layout)

        case .loadConfig(let isDark):
            send(.configLoaded(configLoader.load(isDark: isDark)))

        case .applyConfig(let config):
            sessions.apply(config)

        case .playSound(let sound, let tab):
            play(sound, for: tab)
        }
    }

    /// Plays the sound of a tab, unless the tab was heard a moment ago. A sound that
    /// cannot be found is named in the log, and nothing is heard.
    private func play(_ sound: AttentionSound, for tab: WorkspaceTab.ID) {
        guard soundThrottle.allows(tab) else {
            return
        }

        do {
            try sounds.play(sound)
        } catch {
            soundLogger.error("\(error.message, privacy: .public)")
        }
    }

    /// Finds out whether the session a tab came back with can be resumed, and reports
    /// the answer. The look goes through files, so it is not waited for here.
    private func checkClaudeSession(_ session: ClaudeSession, of tab: WorkspaceTab.ID) {
        Task {
            let canResume = await claudeSessions.canResume(session)

            send(.tabs(.claudeSessionChecked(tab, canResume: canResume), in: tab.workspace))
        }
    }

    /// Asks which Claude Code session runs in the tab, a moment from now. A question
    /// that is already on its way is ended: this report is newer than what it will hear.
    private func findClaudeSessionSoon(in tab: WorkspaceTab.ID) {
        sessionLookups.removeValue(forKey: tab)?.cancel()

        sessionQuestions.schedule(tab) { [weak self] in
            guard let self else {
                return
            }

            sessionLookups[tab] = Task { [weak self] in
                await self?.findClaudeSession(in: tab)
            }
        }
    }

    /// Asks Claude Code which session the program in the tab's foreground runs, and
    /// reports a session the tab does not have yet.
    ///
    /// Claude Code can be behind: it lists a session a moment after it starts, and
    /// goes on listing the old one a moment after `/clear`. So a session that is not
    /// listed is asked for a few times, and an answer that changes nothing is asked for
    /// once more. A failure is named in the log, and the tab keeps what it had.
    private func findClaudeSession(in tab: WorkspaceTab.ID) async {
        var heardNothingNew = false

        for _ in 0..<Self.sessionQuestionAttempts {
            // Only Claude Code's own executable is run. Over `ssh`, for example, the
            // status comes from another machine and the program here is `ssh`.
            guard !Task.isCancelled, let program = sessions.foregroundProgram(in: tab), program.isClaudeCode else {
                return
            }

            let found: ClaudeSession?

            do {
                found = try await claudeSessions.session(of: program)
            } catch {
                claudeLogger.error("\(error.message, privacy: .public)")

                return
            }

            // A newer report took this question's place while it was being answered.
            guard !Task.isCancelled else {
                return
            }

            if let found {
                guard found == state.allTabs.first(where: { $0.id == tab })?.claudeSession else {
                    send(.tabs(.claudeSessionFound(tab, found), in: tab.workspace))

                    return
                }

                guard !heardNothingNew else {
                    return
                }

                heardNothingNew = true
            }

            try? await Task.sleep(for: sessionQuestionDelay)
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

    /// Where the shell of each tab is, for the tabs whose shell can tell.
    private func directories(of tabs: [WorkspaceTab.ID]) -> [WorkspaceTab.ID: String] {
        var directories: [WorkspaceTab.ID: String] = [:]

        for tab in tabs {
            directories[tab] = sessions.currentDirectory(in: tab)
        }

        return directories
    }

    private func checkRunningProcesses(_ target: CloseTarget, tabs: [WorkspaceTab.ID]) {
        send(.runningProcessesChecked(target: target, processNames: runningProcessNames(in: tabs)))
    }

    private func runningProcessNames(in tabs: [WorkspaceTab.ID]) -> [String] {
        tabs.compactMap { sessions.runningProcess(in: $0) }
    }
}
