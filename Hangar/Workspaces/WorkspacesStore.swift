//
//  WorkspacesStore.swift
//  Hangar
//

import Observation

/// Holds the state of one window. Views read `state` and send actions; only the reducer
/// changes the state, and the store carries out the side effects the reducer returns.
@Observable
final class WorkspacesStore {
    private(set) var state = WorkspacesState()

    /// Closes the window this store belongs to. Set by the window's root view.
    @ObservationIgnored var closeWindow: () -> Void = {}

    private let sessions: any TerminalSessionManaging
    private let configLoader: any ConfigLoading

    /// Creating a store starts nothing: the window opens its first workspace when it appears.
    init(
        sessions: any TerminalSessionManaging = TerminalSessions(),
        configLoader: any ConfigLoading = FileConfigLoader()
    ) {
        self.sessions = sessions
        self.configLoader = configLoader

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
            sessions.start(tab, config: state.config)

        case .tabs(.endSession(let tab)):
            sessions.end(tab)

        case .tabs(.checkRunningProcess(let tab)):
            checkRunningProcesses(.tab(tab), tabs: [tab])

        case .tabs(.focusTerminal(let tab)):
            sessions.focus(tab)

        case .checkRunningProcesses(let target, let tabs):
            checkRunningProcesses(target, tabs: tabs)

        case .closeWindow:
            closeWindow()

        case .loadConfig(let isDark):
            send(.configLoaded(configLoader.load(isDark: isDark)))

        case .applyConfig(let config):
            sessions.apply(config)
        }
    }

    private func checkRunningProcesses(_ target: CloseTarget, tabs: [WorkspaceTab.ID]) {
        send(.runningProcessesChecked(target: target, processNames: runningProcessNames(in: tabs)))
    }

    private func runningProcessNames(in tabs: [WorkspaceTab.ID]) -> [String] {
        tabs.compactMap { sessions.runningProcess(in: $0) }
    }
}
