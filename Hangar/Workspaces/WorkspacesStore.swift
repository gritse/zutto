//
//  WorkspacesStore.swift
//  Hangar
//

import Observation

/// Holds the workspace state of one window. Views read `state` and send actions;
/// only the reducer changes the state.
@Observable
final class WorkspacesStore {
    private(set) var state = WorkspacesState()

    /// Closes the window this store belongs to. Set by the window's root view.
    @ObservationIgnored var closeWindow: () -> Void = {}

    /// A new window starts with one workspace.
    init() {
        send(.addWorkspace)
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
        case .closeWindow:
            closeWindow()
        }
    }
}
