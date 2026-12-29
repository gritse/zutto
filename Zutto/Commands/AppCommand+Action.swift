//
//  AppCommand+Action.swift
//  Zutto
//

nonisolated extension AppCommand {
    /// What choosing the command sends to the window's store, in the window as it is.
    ///
    /// A command names no workspace and no tab: it is about the selected ones, and this
    /// is the one place that looks them up. `nil` for a command that would do nothing in
    /// this state, which is greyed out in the menu.
    func action(in state: WorkspacesState) -> WorkspacesAction? {
        guard isEnabled(in: state) else {
            return nil
        }

        let workspace = state.selectedWorkspace
        let tab = workspace?.selectedTab

        switch self {
        case .newTab:
            // Without a workspace to add it to, a new tab comes in a new workspace.
            return workspace.map { .tabs(.newTab, in: $0.id) } ?? .addWorkspace

        case .newWorkspace: return .addWorkspace
        case .newFolder: return .machine(state.newFolderSection, .newFolderRequested)
        case .closeTab: return Self.closeFrontmost(in: state)
        case .closeOtherTabs: return tab.map { .tabs(.tab($0, .closeOthersRequested), in: $0.workspace) }
        case .closeTabsToTheRight: return tab.map { .tabs(.tab($0, .closeToTheRightRequested), in: $0.workspace) }
        case .closeWorkspace: return workspace.map { .workspace($0.id, .closeRequested) }
        case .closeWindow: return Self.closeOtherWindow(in: state) ?? .closing(.windowCloseRequested)
        case .toggleSidebar: return .toggleSidebar
        case .clearScreen: return workspace.map { .tabs(.clearScreen, in: $0.id) }
        case .showContextMenu: return workspace.map { .tabs(.showContextMenu, in: $0.id) }
        case .nextTab: return workspace.map { .tabs(.selectNextTab, in: $0.id) }
        case .previousTab: return workspace.map { .tabs(.selectPreviousTab, in: $0.id) }
        case .goToTab(let position): return workspace.map { .tabs(.goToTab(position), in: $0.id) }
        case .lastTab: return workspace.map { .tabs(.selectLastTab, in: $0.id) }
        case .nextWorkspace: return .selectNextWorkspace
        case .previousWorkspace: return .selectPreviousWorkspace
        case .reloadConfig: return .config(.reloadRequested)
        case .openSettings: return .settings(.openRequested)
        case .openConfig: return .config(.openRequested)
        case .importClaudeSessions: return .claudeImport(.requested)
        case .configureWithClaude: return .claudeSkill(.requested)
        case .startSearch: return tab.map { Self.search(.start, in: $0) }
        case .endSearch: return tab.map { Self.search(.end, in: $0) }
        case .searchSelection: return tab.map { Self.search(.useSelection, in: $0) }
        case .navigateSearch(let direction): return tab.map { Self.search(.navigate(direction), in: $0) }
        case .reattachTab: return tab.map { .tabs(.tab($0, .reattach), in: $0.workspace) }
        case .detachTab: return tab.map { .tabs(.tab($0, .detach), in: $0.workspace) }
        case .reconnectTab: return tab.map { .tabs(.tab($0, .reconnect), in: $0.workspace) }
        case .endEverything: return .endEverythingRequested
        case .renewSessions: return .renewSessionsRequested
        case .checkForUpdates: return .updates(.checkRequested)
        case .newSplit(let direction): return tab.map { .tabs(.tab($0, .split(direction)), in: $0.workspace) }
        case .goToSplit(let focus): return workspace.map { .tabs(.selectPane(focus), in: $0.id) }
        case .movePane(let direction): return tab.map { .tabs(.tab($0, .movePane(direction)), in: $0.workspace) }
        case .movePaneToNewTab: return tab.map { .tabs(.tab($0, .movePaneToNewTab), in: $0.workspace) }
        case .unsplitAll: return tab.map { .tabs(.tab($0, .unsplitAll), in: $0.workspace) }
        }
    }

    /// A search action on one tab, as the window takes it.
    private static func search(_ action: SearchAction, in tab: WorkspaceTab.ID) -> WorkspacesAction {
        .tabs(.search(action, in: tab), in: tab.workspace)
    }

    /// What "Close Tab" asks to close: what is in front, the innermost first. That is
    /// the selected tab of the selected workspace, like its close button. In a workspace
    /// with no tabs, that workspace. When it is the only workspace, or none is selected,
    /// the window, which quits the app. While another window is in front, that one.
    private static func closeFrontmost(in state: WorkspacesState) -> WorkspacesAction {
        if let other = closeOtherWindow(in: state) {
            return other
        }

        guard let workspace = state.selectedWorkspace else {
            return .closing(.windowCloseRequested)
        }

        guard let tab = workspace.selectedTab else {
            return state.shownWorkspaces.count == 1 ? .closing(.windowCloseRequested) : .workspace(workspace.id, .closeRequested)
        }

        return .tabs(.tab(tab, .closeRequested), in: workspace.id)
    }

    /// What closes the window in front when it is another than Zutto's own, or `nil`.
    private static func closeOtherWindow(in state: WorkspacesState) -> WorkspacesAction? {
        switch state.frontWindow {
        case .own, nil: nil
        case .settings: .settings(.closeRequested)
        case .other: .otherWindowCloseRequested
        }
    }

    /// What is about the app and not about its window, and so works also with no window in
    /// front, as while Zutto's own is in the Dock.
    static let worksWithoutWindow: Set<AppCommand> = [.openSettings, .openConfig, .reloadConfig, .checkForUpdates]

    /// What works while another window than Zutto's own is in front: that, and closing the
    /// one in front. Every other command is about the window behind it, which must not
    /// change unseen.
    private static let worksFromOtherWindows = worksWithoutWindow.union([.closeTab, .closeWindow])

    /// Whether it works with that window in front, or with none.
    private func works(from window: FrontWindow?) -> Bool {
        switch window {
        case .own: true
        case .settings, .other: Self.worksFromOtherWindows.contains(self)
        case nil: Self.worksWithoutWindow.contains(self)
        }
    }

    /// Whether choosing the command would do something in this state. A command that
    /// would do nothing is greyed out in the menu.
    ///
    /// A tab that is not on the relay has one terminal view for as long as it is open,
    /// so the two commands that change the view do nothing for it. A tab that is
    /// detached has no view to detach, and none to search in. A tab whose session is
    /// gone has nobody to ask for a view, or to give one up to: the view it has says
    /// what happened, and can be searched. Only a tab on a machine that can be worked
    /// on is tried again, and only after a loss that trying again can mend.
    func isEnabled(in state: WorkspacesState) -> Bool {
        guard works(from: state.frontWindow) else {
            return false
        }

        let tabs = state.selectedWorkspace?.tabs ?? []
        let entries = state.selectedWorkspace?.entries.count ?? 0
        let selected = state.selectedWorkspace?.selectedTab
        let relay = tabs.first { $0.id == selected }?.relay

        return switch self {
        case .newTab, .closeTab, .closeWindow, .toggleSidebar, .reloadConfig, .openSettings, .openConfig, .configureWithClaude: true
        case .newWorkspace: state.canAddWorkspace
        // A second question would take the first one's place, and its workspace.
        case .newFolder: state.newFolderPrompt == nil && !state.recentDirectories.isChoosing && state.takesNewFolders(in: state.newFolderSection)
        case .importClaudeSessions: state.claudeImport?.hasSheet != true && state.claudeImportUnavailable == nil
        case .closeOtherTabs: state.selectedWorkspace?.canCloseOtherTabs ?? false
        case .closeTabsToTheRight: state.selectedWorkspace?.canCloseTabsToTheRight ?? false
        case .closeWorkspace: state.selectedWorkspace != nil
        case .clearScreen: state.selectedWorkspace?.selectedTab != nil
        // A split is one entry of the strip, which these go by.
        case .nextTab, .previousTab: entries > 1
        case .goToTab(let position): entries >= position
        case .lastTab: entries > 0
        case .nextWorkspace, .previousWorkspace: state.shownWorkspaces.count > 1
        case .startSearch, .searchSelection, .showContextMenu: selected != nil && relay?.phase.hasView != false
        case .endSearch: state.selectedWorkspace?.selectedSearch != nil
        case .navigateSearch: state.selectedWorkspace?.selectedSearch?.canNavigate == true
        case .reattachTab: relay?.phase.isConnected == true
        case .detachTab: relay?.phase == .attached

        case .reconnectTab:
            relay?.phase.loss?.canBeTriedAgain == true && state.selectedWorkspace.flatMap(state.host(of:))?.machine != nil

        case .endEverything: state.canEndEverything
        case .renewSessions: state.canRenewSessions
        case .checkForUpdates: state.updates.canCheck
        case .newSplit: state.canSplit
        case .goToSplit(let focus): state.canSelectPane(focus)
        case .movePane(let direction): selected.map { state.allows(.movePane($0, direction)) } ?? false
        case .movePaneToNewTab: selected.map { state.allows(.movePaneToNewTab($0)) } ?? false
        case .unsplitAll: selected.map { state.allows(.unsplit($0)) } ?? false
        }
    }
}
