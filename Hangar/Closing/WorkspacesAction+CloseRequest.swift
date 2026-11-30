//
//  WorkspacesAction+CloseRequest.swift
//  Hangar
//

nonisolated extension WorkspacesAction {
    /// Whether the action is the person asking to close something, or to quit. One
    /// close question is open at a time, and while it is, such a request is ignored.
    ///
    /// A Mac that shuts down asks nothing, so its request to quit is not one of them.
    /// Every action is named, so that a new one has to say which it is.
    var isCloseRequest: Bool {
        switch self {
        case .quitRequested(let isSystemShutdown):
            !isSystemShutdown

        case .tabs(let action, _), .tabsOfSelectedWorkspace(let action):
            action.isCloseRequest

        case .requestCloseFrontmost, .requestCloseTabsOtherThanSelected, .requestCloseTabsAfterSelected,
             .requestCloseWorkspace, .requestCloseSelectedWorkspace, .requestCloseWindow:
            true

        case .windowAppeared, .windowActivityChanged, .appWillQuit, .layoutLoaded, .layoutLoadFailed,
             .layoutLeftAlone, .layoutSaveFailed, .layoutSaved, .layoutSaveDue, .directoriesChecked,
             .appearanceChanged, .configLoaded, .reloadConfig, .ghosttyImport, .claudeImport, .addWorkspace,
             .closeWorkspace, .selectWorkspace, .selectNextWorkspace, .selectPreviousWorkspace, .moveWorkspaces,
             .renameWorkspace, .setWorkspaceIcon, .setWorkspaceColor, .resetWorkspaceIcon, .toggleSidebar,
             .setSidebarHidden, .newTab, .focusTerminal, .runningProcessesChecked, .confirmClose, .cancelClose:
            false
        }
    }
}
