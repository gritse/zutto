//
//  WorkspacesStore+Bindings.swift
//  Hangar
//

// Parts of the state as properties, so a view can bind to them with `$store.property`.
// Reading one reads the state; writing one sends an action.

extension WorkspacesStore {
    /// The selected workspace.
    var selection: Workspace.ID? {
        get {
            state.selection
        }
        set {
            send(.selectWorkspace(newValue))
        }
    }

    /// Whether the window is asking to confirm closing something. Dismissing the
    /// question cancels it.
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

    /// Whether the sidebar is hidden.
    var isSidebarHidden: Bool {
        get {
            state.isSidebarHidden
        }
        set {
            send(.setSidebarHidden(newValue))
        }
    }
}
