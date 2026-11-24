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

    /// The terminal of the selected tab, while its session is running.
    var selectedTerminal: HangarTerminalView? {
        guard let tab = state.selectedWorkspace?.selectedTab else {
            return nil
        }

        return sessions.terminal(for: tab)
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

        case .closeWindow:
            closeWindow()

        case .loadConfig(let isDark):
            send(.configLoaded(configLoader.load(isDark: isDark)))

        case .applyConfig(let config):
            sessions.apply(config)
        }
    }
}
