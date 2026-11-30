//
//  TabsReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to the tabs of one workspace and returns the side effects it calls for.
/// This is the only place the tabs change.
///
/// - Parameter config: The settings, which the reducer reads and never changes.
@discardableResult
nonisolated func tabsReduce(workspace: inout Workspace, config: Config, action: TabsAction) -> [TabsEffect] {
    switch action {
    case .addTab(let directory):
        return addTab(to: &workspace, directory: directory)

    case .newTab:
        // With inheriting off, or without a tab to inherit from, a new tab starts at home.
        guard config.newTabsInheritDirectory, let selected = workspace.selectedTab else {
            return addTab(to: &workspace, directory: nil)
        }

        return [.checkDirectoryForNewTab(selected)]

    case .newTabDirectoryChecked(let directory):
        return addTab(to: &workspace, directory: directory)

    case .requestCloseTab(let id):
        guard workspace.tabs[id: id] != nil else {
            return []
        }

        return [.checkRunningProcesses(.tab(id), tabs: [id])]

    case .requestCloseOtherTabs(let id):
        return requestClose(workspace.tabs.ids(otherThan: id), keeping: id)

    case .requestCloseTabsToTheRight(let id):
        return requestClose(workspace.tabs.ids(after: id), keeping: id)

    case .closeTab(let id):
        return closeTab(id, in: &workspace)

    case .closeTabs(let ids, let kept):
        let effects = ids.flatMap { closeTab($0, in: &workspace) }

        if workspace.tabs[id: kept] != nil {
            workspace.selectedTab = kept
        }

        return effects

    case .selectTab(let id):
        workspace.selectedTab = id

        return []

    case .goToTab(let position):
        guard workspace.tabs.indices.contains(position - 1) else {
            return []
        }

        workspace.selectedTab = workspace.tabs[position - 1].id

        return []

    case .selectLastTab:
        workspace.selectedTab = workspace.tabs.last?.id ?? workspace.selectedTab

        return []

    case .selectNextTab:
        workspace.selectedTab = workspace.tabs.id(steppingFrom: workspace.selectedTab, by: 1)

        return []

    case .selectPreviousTab:
        workspace.selectedTab = workspace.tabs.id(steppingFrom: workspace.selectedTab, by: -1)

        return []

    case .moveTabs(let ids, let target):
        workspace.tabs.move(ids: ids, before: target)

        return []

    case .terminal(let id, let event):
        return apply(event, toTab: id, in: &workspace, config: config)

    case .claudeSessionFound(let id, let session):
        // The answer can come after Claude Code is gone from the tab, or after the
        // setting that keeps sessions was turned off.
        guard config.restoresClaudeSessions, workspace.tabs[id: id]?.isRunningClaudeCode == true else {
            return []
        }

        workspace.tabs[id: id]?.claudeSession = session

        return []

    case .claudeSessionChecked(let id, let canResume):
        guard config.restoresClaudeSessions, let tab = workspace.tabs[id: id] else {
            return []
        }

        guard let command = tab.claudeSession?.command(resuming: canResume) else {
            return []
        }

        return [.enterCommand(id, command)]

    case .renameTab(let id, let name):
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        workspace.tabs[id: id]?.name = name.isEmpty ? nil : name

        return []

    case .focusTerminal:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.focusTerminal(tab)]

    case .search(let action, let id):
        return search(action, inTab: id, of: &workspace)

    case .searchInSelectedTab(let action):
        guard let tab = workspace.selectedTab else {
            return []
        }

        return search(action, inTab: tab, of: &workspace)

    case .clearScreen:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.clearScreen(tab)]
    }
}

/// Asks what is running in the tabs before they are closed. With no tab to close,
/// nothing is asked.
private nonisolated func requestClose(_ tabs: [WorkspaceTab.ID], keeping kept: WorkspaceTab.ID) -> [TabsEffect] {
    guard !tabs.isEmpty else {
        return []
    }

    return [.checkRunningProcesses(.tabs(tabs, keeping: kept), tabs: tabs)]
}

/// Hands a search action on to the search of one tab, and passes on what it asks of that
/// tab's terminal. A find bar that closed gives the keyboard back to the terminal.
private nonisolated func search(
    _ action: SearchAction,
    inTab id: WorkspaceTab.ID,
    of workspace: inout Workspace
) -> [TabsEffect] {
    guard let index = workspace.tabs.firstIndex(id: id) else {
        return []
    }

    let wasOpen = workspace.tabs[index].search != nil

    var effects = searchReduce(search: &workspace.tabs[index].search, action: action)
        .map { TabsEffect.search($0, in: id) }

    if wasOpen, workspace.tabs[index].search == nil {
        effects.append(.focusTerminal(id))
    }

    return effects
}

/// Appends a tab, selects it and asks for its shell. The shell starts in `directory`,
/// or in the home directory without one.
private nonisolated func addTab(to workspace: inout Workspace, directory: String?) -> [TabsEffect] {
    workspace.createdTabCount += 1

    let tab = WorkspaceTab(
        id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount),
        directory: directory
    )

    workspace.tabs.append(tab)
    workspace.selectedTab = tab.id

    return [.startSession(tab.id)]
}

/// Removes a tab and asks for its shell to end. The selection moves on if it was on that tab.
private nonisolated func closeTab(_ id: WorkspaceTab.ID, in workspace: inout Workspace) -> [TabsEffect] {
    guard workspace.tabs[id: id] != nil else {
        return []
    }

    workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab)

    return [.endSession(id)]
}

/// A shell that ends sooner than this after it started did not end because the person
/// was done with it: something is wrong with the shell or its startup files.
private nonisolated let earlyExit = Duration.seconds(1)

/// What a report from a tab's terminal means for the tab. A new title or program status
/// is recorded, and an empty title clears the one before it. A command that was entered
/// brings the directory the shell is in now. A program that gets blocked, finishes or
/// fails makes the tab ask for attention, and one that goes on stops it asking. A shell
/// that ended closes its tab, unless it ended right after it started: that tab stays
/// open with a message, or a broken shell would make tabs vanish without a word.
///
/// The Claude Code session of the tab follows what is reported: see
/// `followClaudeSession`. It is forgotten, too, when a command is entered at the shell
/// while no program reports.
private nonisolated func apply(
    _ event: TerminalEvent,
    toTab id: WorkspaceTab.ID,
    in workspace: inout Workspace,
    config: Config
) -> [TabsEffect] {
    guard let index = workspace.tabs.firstIndex(id: id) else {
        return []
    }

    switch event {
    case .titleChanged(let title):
        // A program clears the title it set by sending an empty one, as Claude Code does
        // when it exits. The tab then shows its fallback again instead of nothing.
        let isBlank = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        workspace.tabs[index].title = isBlank ? nil : title

        return []

    case .commandEntered(let directory):
        // A shell that cannot tell where it is leaves the tab the directory it had.
        if let directory {
            workspace.tabs[index].directory = directory
        }

        // With no program reporting, the command was entered at the shell: a session
        // that was brought back, or could not be, is not what the tab is for any more.
        if workspace.tabs[index].status == nil {
            workspace.tabs[index].claudeSession = nil
        }

        return []

    case .programStatusChanged(let status):
        let isNewActivity = status?.activity != workspace.tabs[index].status?.activity

        record(status, onTabAt: index, in: &workspace, isNewActivity: isNewActivity)

        return followClaudeSession(ofTabAt: index, in: &workspace, config: config, isNewActivity: isNewActivity)

    case .exited(let code, let ranFor):
        guard let ranFor, ranFor < earlyExit else {
            return closeTab(id, in: &workspace)
        }

        return [.showExitMessage(id, code: code)]
    }
}

/// Records what the program in a tab reported about itself.
///
/// What a program takes up next is news the person has not seen yet. So a program that
/// gets blocked, finishes or fails makes the tab ask for attention, and one that goes
/// on stops it asking. A report that repeats the activity, with a new message for
/// example, is no news: a mark the person has already seen must not come back.
private nonisolated func record(
    _ status: ProgramStatus?,
    onTabAt index: Int,
    in workspace: inout Workspace,
    isNewActivity: Bool
) {
    workspace.tabs[index].status = status

    if isNewActivity {
        workspace.tabs[index].outcomeWasSeen = false
    }
}

/// What the report a tab just recorded means for its Claude Code session.
///
/// A report from Claude Code asks which session it is in when the session may be new:
/// the tab has none yet, the activity changed, or Claude Code is idle, as it is after
/// `/clear`, which starts a new session without changing the activity. A report that
/// only repeats that it is at work, with a new message, asks nothing: Claude Code sends
/// many of those. The session is forgotten once Claude Code is gone from the tab:
/// another program reports, or none does. With the setting that brings sessions back
/// turned off, no session is asked for or kept.
private nonisolated func followClaudeSession(
    ofTabAt index: Int,
    in workspace: inout Workspace,
    config: Config,
    isNewActivity: Bool
) -> [TabsEffect] {
    let tab = workspace.tabs[index]

    guard config.restoresClaudeSessions, tab.isRunningClaudeCode else {
        workspace.tabs[index].claudeSession = nil

        return []
    }

    let mayBeNew = tab.claudeSession == nil || isNewActivity || tab.status?.activity == .idle

    return mayBeNew ? [.findClaudeSession(tab.id, known: tab.claudeSession)] : []
}
