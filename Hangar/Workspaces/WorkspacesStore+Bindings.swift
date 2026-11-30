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

    /// Whether the sidebar is hidden.
    var isSidebarHidden: Bool {
        get {
            state.isSidebarHidden
        }
        set {
            send(.setSidebarHidden(newValue))
        }
    }

    /// Whether the window is asking whether to copy the person's Ghostty settings.
    /// Dismissing the question declines.
    var isOfferingGhosttyImport: Bool {
        get {
            state.ghosttyImport == .offered
        }
        set {
            if !newValue {
                send(.ghosttyImport(.declined))
            }
        }
    }

    /// Why copying the Ghostty settings failed, while the window says so. Clearing it
    /// puts the failure away.
    var ghosttyImportFailure: String? {
        get {
            guard case .failed(let message) = state.ghosttyImport else {
                return nil
            }

            return message
        }
        set {
            if newValue == nil {
                send(.ghosttyImport(.failureDismissed))
            }
        }
    }

    /// Whether the sheet that imports Claude Code sessions is on screen. Dismissing it
    /// cancels the import.
    var isImportingClaudeSessions: Bool {
        get {
            state.showsClaudeImport
        }
        set {
            if !newValue {
                send(.claudeImport(.cancelled))
            }
        }
    }
}
