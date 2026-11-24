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

    /// Runs the reducer before returning, so the new state is readable right away.
    func send(_ action: WorkspacesAction) {
        workspacesReduce(state: &state, action: action)
    }
}
