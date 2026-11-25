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
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Layout")

    /// Creating a store starts nothing: the window brings its workspaces back when it appears.
    ///
    /// - Parameter layoutStore: Where the layout is kept between launches. It has no
    ///   default, so that no test or preview reaches the person's real layout by accident.
    init(
        sessions: any TerminalSessionManaging = TerminalSessions(),
        configLoader: any ConfigLoading = FileConfigLoader(),
        layoutStore: any LayoutStoring
    ) {
        self.sessions = sessions
        self.configLoader = configLoader
        self.layoutStore = layoutStore

        sessions.onAction = { [weak self] action in
            self?.send(action)
        }
    }

    /// The selected workspace as a property, so a view can bind to it with
    /// `$store.selection`. Writing it sends an action.
    var selection: Workspace.ID? {
        get {
            state.selection
        }
        set {
            send(.selectWorkspace(newValue))
        }
    }

    /// Whether the window is asking to confirm closing something, as a property a view
    /// can bind to with `$store.isConfirmingClose`. Dismissing the question cancels it.
    var isConfirmingClose: Bool {
        get {
            state.closeConfirmation != nil
        }
        set {
            if !newValue {
                send(.cancelClose)
            }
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

        case .tabs(.checkRunningProcess(let tab)):
            checkRunningProcesses(.tab(tab), tabs: [tab])

        case .tabs(.focusTerminal(let tab)):
            sessions.focus(tab)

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
        }
    }

    private func loadLayout() {
        do {
            let layout = try layoutStore.load()

            send(.layoutLoaded(layout))
        } catch {
            logger.error("\(error.message, privacy: .public)")

            send(.layoutLoadFailed(message: error.message))
        }
    }

    private func save(_ layout: SavedLayout) {
        do {
            try layoutStore.save(layout)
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
