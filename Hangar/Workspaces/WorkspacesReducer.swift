//
//  WorkspacesReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to a window's state and returns the side effects it calls for.
/// This is the only place the state changes.
///
/// Whatever the action did, the tab the person is looking at afterwards no longer asks
/// for attention because its program finished or failed, and a tab that starts asking
/// is heard, if the settings give it a sound.
///
/// Whatever the action changed in the layout is saved a moment later, once the layout of
/// the last launch has been brought back and until the app quits: the action asks for a
/// save to be scheduled, and several changes in quick succession end in one save. When
/// the save is due it takes two steps: first the question where every shell is, then,
/// with the answer, the save itself. Quitting saves at once.
@discardableResult
nonisolated func workspacesReduce(
    state: inout WorkspacesState,
    action: WorkspacesAction
) -> [WorkspacesEffect] {
    let wasSaving = state.layoutPhase.isSaving
    let layout = state.layout
    let askingBefore = state.attentionByTab

    var effects = reduce(state: &state, action: action)

    attendToTabInFront(in: &state)

    if let sound = soundOfTabThatStartedAsking(in: state, askingBefore: askingBefore) {
        effects.append(sound)
    }

    // The answer is saved by its own case, and must not schedule another save.
    if case .directoriesChecked = action {
        return effects
    }

    if wasSaving, state.layoutPhase.isSaving, state.layout != layout {
        effects.append(.scheduleLayoutSave)
    }

    return effects
}

/// Takes the attention mark off the tab the person is looking at, when seeing the tab
/// answers it: its program finished or failed. A program that needs input keeps its
/// mark there, because it goes on waiting.
///
/// It runs after every action, so it does not matter how the tab came in front, by
/// being selected or because another tab or workspace closed, nor whether it was in
/// front already when its program asked.
private nonisolated func attendToTabInFront(in state: inout WorkspacesState) {
    guard let inFront = state.tabInFront, let workspace = state.selectedIndex else {
        return
    }

    guard let tab = state.workspaces[workspace].tabs.firstIndex(id: inFront) else {
        return
    }

    guard state.workspaces[workspace].tabs[tab].attention?.endsWhenSeen == true else {
        return
    }

    state.workspaces[workspace].tabs[tab].outcomeWasSeen = true
}

/// The sound for the tab that asks for attention now and did not before the action, or
/// asked for another reason. Of several such tabs the one with the most urgent reason
/// is heard, for all of them. `nil` when no tab started asking, or the settings give
/// that reason no sound.
///
/// The tab the person is looking at is heard too, unless the settings keep it quiet.
private nonisolated func soundOfTabThatStartedAsking(
    in state: WorkspacesState,
    askingBefore: [WorkspaceTab.ID: Attention]
) -> WorkspacesEffect? {
    var loudest: (tab: WorkspaceTab.ID, attention: Attention)?

    for tab in state.allTabs {
        guard let attention = tab.attention, askingBefore[tab.id] != attention else {
            continue
        }

        guard state.config.soundsInFocusedTab || tab.id != state.tabInFront else {
            continue
        }

        if let loudest, loudest.attention >= attention {
            continue
        }

        loudest = (tab.id, attention)
    }

    guard let loudest, let sound = state.config.attentionSound(for: loudest.attention) else {
        return nil
    }

    return .playSound(sound, for: loudest.tab)
}

private nonisolated func reduce(state: inout WorkspacesState, action: WorkspacesAction) -> [WorkspacesEffect] {
    // One question at a time: while one is open, a request to close anything, or to
    // quit, is ignored.
    if action.isCloseRequest, state.closeConfirmation != nil {
        return []
    }

    switch action {
    case .windowAppeared:
        guard state.layoutPhase == .idle else {
            return []
        }

        // Once the window has its content, it finds out whether to offer Ghostty's settings.
        guard state.config.savesWindowState else {
            state.layoutPhase = .off

            return addWorkspace(startingIn: nil, in: &state).effects + [.ghosttyImport(.check)]
        }

        return [.loadLayout, .ghosttyImport(.check)]

    case .quitRequested(let isSystemShutdown):
        // Logging out, restarting and shutting down are not held up by a question.
        guard !isSystemShutdown else {
            state.isQuitting = true

            return withdrawQuestion(in: &state)
        }

        guard !state.isQuitting else {
            return []
        }

        return [.checkRunningProcesses(.app, tabs: state.allTabs.map(\.id))]

    case .appWillQuit:
        guard state.layoutPhase.isSaving else {
            state.layoutPhase = .closed

            return []
        }

        state.layoutPhase = .closing

        // The last save is made now, and a save that was waiting is not made after it.
        return [.cancelLayoutSave, .checkDirectories(state.allTabs.map(\.id))]

    case .layoutSaveDue:
        guard state.layoutPhase.isSaving else {
            return []
        }

        return [.checkDirectories(state.allTabs.map(\.id))]

    case .layoutLoaded(let layout):
        guard state.layoutPhase == .idle else {
            return []
        }

        state.layoutPhase = .loaded

        return restore(layout, in: &state)

    case .layoutLoadFailed(let message):
        guard state.layoutPhase == .idle else {
            return []
        }

        state.layoutPhase = .failed(message: message)

        return addWorkspace(startingIn: nil, in: &state).effects

    case .layoutLeftAlone(let message):
        guard state.layoutPhase == .idle else {
            return []
        }

        state.layoutPhase = .suspended(message: message)

        return addWorkspace(startingIn: nil, in: &state).effects

    case .layoutSaved:
        if case .failed = state.layoutPhase {
            state.layoutPhase = .loaded
        }

        return []

    case .layoutSaveFailed(let message):
        guard state.layoutPhase.isSaving else {
            return []
        }

        state.layoutPhase = .failed(message: message)

        return []

    case .directoriesChecked(let directories):
        switch state.layoutPhase {
        case .idle, .off, .suspended, .closed:
            return []

        case .closing:
            state.layoutPhase = .closed

        case .loaded, .failed:
            break
        }

        setDirectories(directories, in: &state)

        return [.saveLayout(state.layout)]

    case .windowActivityChanged(let isActive):
        state.isWindowActive = isActive

        return []

    case .appearanceChanged(let isDark):
        state.isDark = isDark

        return [.loadConfig(isDark: isDark)]

    case .reloadConfig:
        return [.loadConfig(isDark: state.isDark)]

    case .configLoaded(let config):
        state.config = config
        state.layoutPhase = layoutPhase(state.layoutPhase, keepingLayout: config.savesWindowState)

        return [.applyConfig(config)]

    case .ghosttyImport(let action):
        var effects = ghosttyImportReduce(phase: &state.ghosttyImport, action: action).map(WorkspacesEffect.ghosttyImport)

        // The settings that were just copied are read at once.
        if action == .copied {
            effects.append(.loadConfig(isDark: state.isDark))
        }

        return effects

    case .claudeImport(let action):
        // The import is told about the tabs the window has now, before "Import" adds any.
        let result = claudeImportReduce(claudeImport: &state.claudeImport, ownTabs: state.allTabs, action: action)

        return result.effects.map(WorkspacesEffect.claudeImport) + addWorkspaces(resuming: result.imported, in: &state)

    case .addWorkspace:
        return addWorkspace(startingIn: nil, in: &state).effects

    case .closeWorkspace(let id):
        let closed = state.workspaces.filter { $0.id == id }

        state.selection = state.workspaces.remove(id: id, selection: state.selection)

        return endSessions(of: closed) + withdrawQuestionAboutWhatIsGone(in: &state)

    case .selectWorkspace(let id):
        state.selection = id

        return []

    case .selectNextWorkspace:
        state.selection = state.workspaces.id(steppingFrom: state.selection, by: 1)

        return []

    case .selectPreviousWorkspace:
        state.selection = state.workspaces.id(steppingFrom: state.selection, by: -1)

        return []

    case .toggleSidebar:
        state.isSidebarHidden.toggle()

        return []

    case .setSidebarHidden(let isHidden):
        state.isSidebarHidden = isHidden

        return []

    case .moveWorkspaces(let ids, let target):
        state.workspaces.move(ids: ids, before: target)

        return []

    case .workspace(let id, let action):
        return apply(action, toWorkspace: id, in: &state)

    case .tabs(let action, let id):
        guard let index = state.workspaces.firstIndex(id: id) else {
            return []
        }

        let hadTabs = !state.workspaces[index].tabs.isEmpty

        var effects = tabsReduce(workspace: &state.workspaces[index], config: state.config, action: action)
            .map(WorkspacesEffect.tabs)

        // The one place a workspace follows its last tab out, so that every way a tab
        // goes away comes through it: closed by the person, or left by its shell.
        if hadTabs, state.workspaces[index].tabs.isEmpty, closesWhenEmpty(in: state) {
            effects += reduce(state: &state, action: .closeWorkspace(id))
        }

        // The tab may be gone now, for example because its shell ended, while a question
        // about closing it is open.
        return effects + withdrawQuestionAboutWhatIsGone(in: &state)

    case .tabsOfSelectedWorkspace(let action):
        guard let workspace = state.selectedWorkspace else {
            return []
        }

        return reduce(state: &state, action: .tabs(action, in: workspace.id))

    case .newTab:
        guard let workspace = state.selectedWorkspace else {
            return addWorkspace(startingIn: nil, in: &state).effects
        }

        return reduce(state: &state, action: .tabs(.newTab, in: workspace.id))

    case .focusTerminal:
        return focusTerminalInFront(in: state)

    case .requestCloseFrontmost:
        guard let workspace = state.selectedWorkspace else {
            return reduce(state: &state, action: .requestCloseWindow)
        }

        guard let tab = workspace.selectedTab else {
            // A workspace with no tabs closes itself. The only one takes the window along.
            let isOnlyWorkspace = state.workspaces.count == 1

            return reduce(state: &state, action: isOnlyWorkspace ? .requestCloseWindow : .workspace(workspace.id, .closeRequested))
        }

        return reduce(state: &state, action: .tabs(.requestCloseTab(tab), in: workspace.id))

    case .requestCloseTabsOtherThanSelected:
        guard let workspace = state.selectedWorkspace, let tab = workspace.selectedTab else {
            return []
        }

        return reduce(state: &state, action: .tabs(.requestCloseOtherTabs(tab), in: workspace.id))

    case .requestCloseTabsAfterSelected:
        guard let workspace = state.selectedWorkspace, let tab = workspace.selectedTab else {
            return []
        }

        return reduce(state: &state, action: .tabs(.requestCloseTabsToTheRight(tab), in: workspace.id))

    case .requestCloseSelectedWorkspace:
        guard let workspace = state.selectedWorkspace else {
            return []
        }

        return apply(.closeRequested, toWorkspace: workspace.id, in: &state)

    case .requestCloseWindow:
        // Once the app is quitting, the window closes with it and nothing is left to ask.
        guard !state.isQuitting else {
            return []
        }

        return [.quit]

    case .runningProcessesChecked(let target, let processNames):
        // An answer that comes while another question is open is dropped with its request.
        guard state.closeConfirmation == nil else {
            return []
        }

        guard !processNames.isEmpty else {
            return close(target, in: &state)
        }

        let confirmation = CloseConfirmation(target: target, processNames: processNames)

        state.closeConfirmation = confirmation

        return [.askToClose(confirmation)]

    case .confirmClose:
        guard let target = state.closeConfirmation?.target else {
            return []
        }

        state.closeConfirmation = nil

        // The app is waiting for the answer to its own question, and only for that one.
        return close(target, in: &state) + (target == .app ? [.answerQuit(true)] : [])

    case .cancelClose:
        let target = state.closeConfirmation?.target

        state.closeConfirmation = nil

        return target == .app ? [.answerQuit(false)] : []
    }
}

/// What the person did to one workspace, in its row of the sidebar. A workspace that is
/// gone by then is left alone.
private nonisolated func apply(
    _ action: WorkspaceAction,
    toWorkspace id: Workspace.ID,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    switch action {
    case .rename(let name):
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        state.workspaces[id: id]?.name = name.isEmpty ? nil : name

        return []

    case .renameEnded:
        return focusTerminalInFront(in: state)

    case .iconPicked(let icon):
        state.workspaces[id: id]?.icon = icon

        return []

    case .colorPicked(let color):
        state.workspaces[id: id]?.color = color

        return []

    case .iconReset:
        state.workspaces[id: id]?.icon = nil
        state.workspaces[id: id]?.color = nil

        return []

    case .closeRequested:
        guard let workspace = state.workspaces[id: id] else {
            return []
        }

        return [.checkRunningProcesses(.workspace(id), tabs: workspace.tabs.map(\.id))]
    }
}

/// Gives the keyboard to the terminal of the selected tab in the selected workspace,
/// for example after a rename field went away.
private nonisolated func focusTerminalInFront(in state: WorkspacesState) -> [WorkspacesEffect] {
    guard let tab = state.selectedWorkspace?.selectedTab else {
        return []
    }

    return [.tabs(.focusTerminal(tab))]
}

/// Brings back the saved workspaces and asks for a fresh shell for each of their tabs.
/// A tab that had a Claude Code session running gets it back in that shell, once it is
/// known whether the session can be resumed. With no workspace saved, the window gets
/// its first one.
private nonisolated func restore(_ layout: SavedLayout?, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    state.createdCount = layout?.createdCount ?? 0
    state.isSidebarHidden = layout?.isSidebarHidden ?? false

    // With nothing saved yet this is the first launch, which offers to bring over the
    // Claude Code sessions that run elsewhere. With the setting that brings sessions
    // back turned off, Claude Code is never run to ask, and so not for this either.
    guard let layout else {
        let effects = addWorkspace(startingIn: nil, in: &state).effects

        guard state.config.restoresClaudeSessions else {
            return effects
        }

        return effects + reduce(state: &state, action: .claudeImport(.firstLaunch))
    }

    guard !layout.workspaces.isEmpty else {
        return addWorkspace(startingIn: nil, in: &state).effects
    }

    let workspaces = layout.workspaces.map {
        Workspace(
            saved: $0,
            withDirectories: state.config.restoresTabDirectories,
            withClaudeSessions: state.config.restoresClaudeSessions
        )
    }
    let selected = workspaces.first { $0.id == layout.selection } ?? workspaces.first

    state.workspaces = workspaces
    state.selection = selected?.id

    // A counter that is behind an id in use would hand that id out a second time.
    state.createdCount = max(state.createdCount, workspaces.map(\.id).max() ?? 0)

    return state.allTabs.flatMap { tab -> [WorkspacesEffect] in
        guard let session = tab.claudeSession else {
            return [.tabs(.startSession(tab.id))]
        }

        return [.tabs(.startSession(tab.id)), .tabs(.checkClaudeSession(tab.id, session))]
    }
}

/// Appends a workspace and selects it. It starts with one tab, whose shell starts in
/// `directory`, or in the home directory without one.
///
/// - Returns: The workspace as it was added, and the effects that start its tab.
private nonisolated func addWorkspace(
    startingIn directory: String?,
    in state: inout WorkspacesState
) -> (workspace: Workspace, effects: [WorkspacesEffect]) {
    state.createdCount += 1

    var workspace = Workspace(id: state.createdCount, number: state.freeWorkspaceNumber)

    let effects = tabsReduce(workspace: &workspace, config: state.config, action: .addTab(directory: directory))

    state.workspaces.append(workspace)
    state.selection = workspace.id

    return (workspace, effects.map(WorkspacesEffect.tabs))
}

/// Gives each Claude Code session that is imported a workspace of its own, after the
/// existing ones, and selects the first of them. The workspace's one tab starts in the
/// session's folder and enters the command that resumes the session, or starts Claude
/// Code anew when the session holds no conversation yet. A session whose id is not one
/// Claude Code would give is skipped.
///
/// The sessions keep running where they are: Hangar ends nothing.
private nonisolated func addWorkspaces(
    resuming sessions: [RunningClaudeSession],
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    var effects: [WorkspacesEffect] = []
    var first: Workspace.ID?

    for session in sessions {
        guard let command = ClaudeSession(id: session.id).command(resuming: session.hasConversation) else {
            continue
        }

        let added = addWorkspace(startingIn: session.folder, in: &state)

        effects += added.effects
        first = first ?? added.workspace.id

        // Its one tab, which a new workspace has selected.
        if let tab = added.workspace.selectedTab {
            effects.append(.tabs(.enterCommand(tab, command)))
        }
    }

    if let first {
        state.selection = first
    }

    return effects
}

/// What a change of the "keep the layout" setting does while the app runs. Turning it
/// off stops the saving; turning it on starts saving what is on screen. Before the
/// window has appeared, and once the app is quitting, the setting changes nothing.
private nonisolated func layoutPhase(_ phase: LayoutPhase, keepingLayout: Bool) -> LayoutPhase {
    switch phase {
    case .off where keepingLayout:
        .loaded

    case .loaded where !keepingLayout, .failed where !keepingLayout:
        .off

    default:
        phase
    }
}

/// Records where each shell is. A tab whose shell could not tell keeps the directory it had.
private nonisolated func setDirectories(_ directories: [WorkspaceTab.ID: String], in state: inout WorkspacesState) {
    for workspace in state.workspaces.indices {
        for tab in state.workspaces[workspace].tabs.indices {
            let id = state.workspaces[workspace].tabs[tab].id

            guard let directory = directories[id] else {
                continue
            }

            state.workspaces[workspace].tabs[tab].directory = directory
        }
    }
}

/// Whether a workspace that just lost its last tab closes with it: the setting is on,
/// and it is not the window's only workspace, which stays so that the window does.
private nonisolated func closesWhenEmpty(in state: WorkspacesState) -> Bool {
    state.config.closesWorkspaceWithLastTab && state.workspaces.count > 1
}

/// Closes the target without asking.
private nonisolated func close(_ target: CloseTarget, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    switch target {
    case .tab(let tab):
        return reduce(state: &state, action: .tabs(.closeTab(tab), in: tab.workspace))

    case .tabs(let tabs, let kept):
        return reduce(state: &state, action: .tabs(.closeTabs(tabs, keeping: kept), in: kept.workspace))

    case .workspace(let id):
        return reduce(state: &state, action: .closeWorkspace(id))

    case .app:
        state.isQuitting = true

        return []
    }
}

/// Drops an open question about closing a tab, tabs or a workspace that is no longer there,
/// and takes it off the screen. It can go away on its own while the question is open: a
/// shell ends and takes its tab along, or the workspace around the tab is closed.
private nonisolated func withdrawQuestionAboutWhatIsGone(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    let isGone: Bool

    switch state.closeConfirmation?.target {
    case .tab(let tab):
        isGone = !state.allTabs.contains { $0.id == tab }

    case .tabs(let tabs, _):
        // Tabs that went away on their own leave the question about the others open.
        isGone = !state.allTabs.contains { tabs.contains($0.id) }

    case .workspace(let id):
        isGone = state.workspaces[id: id] == nil

    case .app, nil:
        isGone = false
    }

    return isGone ? withdrawQuestion(in: &state) : []
}

/// Drops the open question, if there is one, and takes it off the screen.
private nonisolated func withdrawQuestion(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    guard state.closeConfirmation != nil else {
        return []
    }

    state.closeConfirmation = nil

    return [.withdrawCloseQuestion]
}

/// The effects that end the session of every tab in the given workspaces.
private nonisolated func endSessions(of workspaces: [Workspace]) -> [WorkspacesEffect] {
    workspaces.flatMap(\.tabs).map { .tabs(.endSession($0.id)) }
}
