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
    case .addTab:
        return addTab(to: &workspace, directory: nil)

    case .newTab:
        // With inheriting off, or without a tab to inherit from, a new tab starts at home.
        guard config.newTabsInheritDirectory, let selected = workspace.selectedTab else {
            return addTab(to: &workspace, directory: nil)
        }

        return [.checkDirectoryForNewTab(selected)]

    case .newTabDirectoryChecked(let directory):
        return addTab(to: &workspace, directory: directory)

    case .requestCloseTab(let id):
        guard workspace.tabs.contains(where: { $0.id == id }) else {
            return []
        }

        return [.checkRunningProcess(id)]

    case .closeTab(let id):
        return closeTab(id, in: &workspace)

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
        return apply(event, toTab: id, in: &workspace)

    case .renameTab(let id, let name):
        guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
            return []
        }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        workspace.tabs[index].name = name.isEmpty ? nil : name

        return []

    case .focusTerminal:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.focusTerminal(tab)]

    case .clearScreen:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.clearScreen(tab)]
    }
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
    guard workspace.tabs.contains(where: { $0.id == id }) else {
        return []
    }

    workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab)

    return [.endSession(id)]
}

/// A shell that ends sooner than this after it started did not end because the person
/// was done with it: something is wrong with the shell or its startup files.
private nonisolated let earlyExit = Duration.seconds(1)

/// What a report from a tab's terminal means for the tab. A new title, directory or
/// program status is recorded, and an empty title clears the one before it. A program
/// that gets blocked, finishes or fails makes the tab ask for attention, and one that
/// goes on stops it asking. A shell that ended closes its tab, unless it ended right
/// after it started: that tab stays open with a message, or a broken shell would make
/// tabs vanish without a word.
private nonisolated func apply(
    _ event: TerminalEvent,
    toTab id: WorkspaceTab.ID,
    in workspace: inout Workspace
) -> [TabsEffect] {
    guard let index = workspace.tabs.firstIndex(where: { $0.id == id }) else {
        return []
    }

    switch event {
    case .titleChanged(let title):
        // A program clears the title it set by sending an empty one, as Claude Code does
        // when it exits. The tab then shows its fallback again instead of nothing.
        let isBlank = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        workspace.tabs[index].title = isBlank ? nil : title

        return []

    case .directoryChanged(let directory):
        workspace.tabs[index].directory = directory

        return []

    case .programStatusChanged(let status):
        let activityBefore = workspace.tabs[index].status?.activity

        workspace.tabs[index].status = status

        // A report that repeats the activity, with a new message for example, asks for
        // nothing new: a mark the person has already seen must not come back.
        guard status?.activity != activityBefore else {
            return []
        }

        workspace.tabs[index].attention = status.flatMap { Attention($0.activity) }

        return []

    case .exited(let code, let ranFor):
        guard let ranFor, ranFor < earlyExit else {
            return closeTab(id, in: &workspace)
        }

        return [.showExitMessage(id, code: code)]
    }
}
