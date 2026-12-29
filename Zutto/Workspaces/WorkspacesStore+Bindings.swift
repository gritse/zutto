//
//  WorkspacesStore+Bindings.swift
//  Zutto
//

// Parts of the state as properties, so a view can bind to them with `$store.property`.
// Reading one reads its part of the state, and is observed on its own; writing one
// sends an action. A sheet that waits for another (`WorkspacesState.sheetToShow`) is
// dismissed only while it is the one that is up, so that nothing is answered unseen.

extension WorkspacesStore {
    /// The row of the selected workspace. No other row is ever selected.
    var sidebarSelection: SidebarRowID? {
        get {
            observed(\.selection, as: \.sidebarSelection).map(SidebarRowID.workspace)
        }
        set {
            if case .workspace(let id) = newValue {
                send(.selectWorkspace(id))
            }
        }
    }

    /// Whether the sidebar is hidden.
    var isSidebarHidden: Bool {
        get {
            observed(\.isSidebarHidden, as: \.isSidebarHidden)
        }
        set {
            send(.setSidebarHidden(newValue))
        }
    }

    /// What the sheet that asks a new folder's name is presented from, while the
    /// question is up. Dismissing the sheet makes nothing.
    var newFolderSheet: NewFolderPrompt? {
        get {
            observed(\.newFolderPrompt, as: \.newFolderSheet)
        }
        set {
            if newValue == nil {
                send(.newFolderCancelled)
            }
        }
    }

    /// Whether the panel that asks for a directory on this Mac is up.
    var isChoosingDirectory: Bool {
        get {
            observed(\.recentDirectories.isChoosing, as: \.isChoosingDirectory)
        }
        set {
            if !newValue {
                send(.recentDirectories(.chooserClosed))
            }
        }
    }

    /// The text in the find bar of a tab of the selected workspace, which is the one
    /// whose find bar is on screen. Writing it searches the tab's terminal. For a tab
    /// without a find bar, and for no tab, it is empty and writing it does nothing.
    subscript(searchTextOf tab: WorkspaceTab.ID?) -> String {
        get {
            guard let tab else {
                return ""
            }

            return selectedWorkspace?.tabs[id: tab]?.search?.text ?? ""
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
            observed(\.ghosttyImport, as: \.isOfferingGhosttyImport) == .offered
        }
        set {
            if !newValue {
                send(.ghosttyImport(.declined))
            }
        }
    }

    /// Whether the window offers to configure Zutto with Claude Code. Dismissing the
    /// offer declines.
    var isOfferingClaudeSkill: Bool {
        get {
            observed(\.claudeSkill, as: \.isOfferingClaudeSkill) == .offered
        }
        set {
            if !newValue {
                send(.claudeSkill(.declined))
            }
        }
    }

    /// Whether the window says that Claude Code was not found. Dismissing it cancels.
    var isClaudeMissing: Bool {
        get {
            observed(\.claudeSkill, as: \.isClaudeMissing) == .claudeMissing
        }
        set {
            if !newValue {
                send(.claudeSkill(.missingDismissed))
            }
        }
    }

    /// Whether the window says that the tab for Claude Code could not be opened.
    /// Dismissing it puts it away.
    var isClaudeTabNotOpened: Bool {
        get {
            observed(\.claudeSkill, as: \.isClaudeTabNotOpened) == .tabNotOpened
        }
        set {
            if !newValue {
                send(.claudeSkill(.failureDismissed))
            }
        }
    }

    /// Why the skill or the config could not be written, while the window says so.
    /// Clearing it puts the failure away.
    var claudeSkillFailure: String? {
        get {
            guard case .failed(let message) = observed(\.claudeSkill, as: \.claudeSkillFailure) else {
                return nil
            }

            return message
        }
        set {
            if newValue == nil {
                send(.claudeSkill(.failureDismissed))
            }
        }
    }

    /// Why copying the Ghostty settings failed, while the window says so. Clearing it
    /// puts the failure away.
    var ghosttyImportFailure: String? {
        get {
            guard case .failed(let message) = observed(\.ghosttyImport, as: \.ghosttyImportFailure) else {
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

    /// What copying the Ghostty settings took over and left out, in words, while the
    /// window says so. Clearing it puts the summary away.
    var ghosttyImportSummary: String? {
        get {
            guard case .copied(let summary) = observed(\.ghosttyImport, as: \.ghosttyImportSummary) else {
                return nil
            }

            return summary.message
        }
        set {
            if newValue == nil {
                send(.ghosttyImport(.summaryDismissed))
            }
        }
    }

    /// The alert that machines in the list need this version of Zutto, once every one
    /// switched on had its first answer. Clearing it puts the alert away for the rest of
    /// the run.
    var agentUpdateNotice: AgentUpdateNotice? {
        get {
            observed(\.agentUpdateNoticeToShow, as: \.agentUpdateNotice)
        }
        set {
            if newValue == nil, state.sheetToShow == .agentUpdate {
                send(.agentUpdateNoticeDismissed)
            }
        }
    }

    /// The question before a change of the list of machines, asked in this window.
    /// Dismissing it changes nothing.
    var ownRemotesQuestion: RemotesQuestion? {
        get {
            observed(\.ownRemotesQuestion, as: \.ownRemotesQuestion)
        }
        set {
            if newValue == nil, state.sheetToShow == .machinesQuestion {
                send(.remotes(.changeDeclined))
            }
        }
    }

    /// Why a change of the list of machines was not made, while the window says so.
    /// Clearing it puts the failure away.
    var remotesWriteFailure: String? {
        get {
            observed(\.machinesFailureToShow, as: \.remotesWriteFailure)
        }
        set {
            if newValue == nil, state.sheetToShow == .machinesFailure {
                send(.remotes(.writeFailureDismissed))
            }
        }
    }

    /// Why Zutto's config could not be opened for editing, while the window says so.
    /// Clearing it puts the failure away.
    var configOpenFailure: String? {
        get {
            observed(\.configFailureToShow, as: \.configOpenFailure)
        }
        set {
            if newValue == nil, state.sheetToShow == .configFailure {
                send(.config(.openFailureDismissed))
            }
        }
    }

    /// What the clipboard's sheet is presented from, while a program in the shown tab
    /// waits for the person. Dismissing the sheet denies what it asked.
    var clipboardSheet: ClipboardSheetItem? {
        get {
            observed(\.clipboardSheet, as: \.clipboardSheet)
        }
        set {
            guard newValue == nil, let shown = state.clipboardSheet else {
                return
            }

            send(.clipboard(.answered(shown.tab, number: shown.number, .deny)))
        }
    }

    /// What the sheet of the import of Claude Code sessions is presented from, while it
    /// is on screen. Dismissing the sheet cancels the import.
    var claudeImportSheet: ClaudeImportSheetItem? {
        get {
            observed(\.claudeImportSheet, as: \.claudeImportSheet).map(ClaudeImportSheetItem.init)
        }
        set {
            if newValue == nil, state.sheetToShow == .claudeImport {
                send(.claudeImport(.cancelled))
            }
        }
    }
}
