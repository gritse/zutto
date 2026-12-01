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

    /// The text in the find bar of a tab. Writing it searches the tab's terminal. For a
    /// tab without a find bar, and for no tab, it is empty and writing it does nothing.
    subscript(searchTextOf tab: WorkspaceTab.ID?) -> String {
        get {
            tab.map(state.searchText(of:)) ?? ""
        }
        set {
            if let tab {
                send(.tabs(.search(.textChanged(newValue), in: tab), in: tab.workspace))
            }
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

    /// What the sheet of the import of Claude Code sessions is presented from, while it
    /// is on screen. Dismissing the sheet cancels the import.
    var claudeImportSheet: ClaudeImportSheetItem? {
        get {
            state.claudeImportSheet.map(ClaudeImportSheetItem.init)
        }
        set {
            if newValue == nil {
                send(.claudeImport(.cancelled))
            }
        }
    }
}
