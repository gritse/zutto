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
/// is heard, if the settings give it a sound. A tab that moved to another workspace is
/// not heard again for what it asked before the move: see `followingMoves(_:in:)`. A
/// tab that finds its session again after a launch is not heard for what its program
/// did while the app was closed.
///
/// Whatever the action changed in the layout is saved a moment later, once the layout of
/// the last launch has been brought back and until the app quits: the action asks for a
/// save to be scheduled. What a save takes is the layout's own: see `layoutReduce`.
@discardableResult
nonisolated func workspacesReduce(
    state: inout WorkspacesState,
    action: WorkspacesAction
) -> [WorkspacesEffect] {
    let wasSaving = state.layoutPhase.isSaving
    let layout = state.layout
    let askingBefore = state.attentionByTab
    let comingBack = state.tabsFindingTheirSessions

    var effects = reduce(state: &state, action: action)

    attendToTabInFront(in: &state)

    let asked = followingMoves(askingBefore, in: effects)

    if let sound = soundOfTabThatStartedAsking(in: state, askingBefore: asked, quiet: comingBack) {
        effects.append(sound)
    }

    // The layout that this very action saves needs no save a moment later: the
    // directories it was saved with are a change to it too.
    let isSavedNow = effects.contains { effect in
        if case .layout(.save) = effect {
            return true
        }

        return false
    }

    if wasSaving, state.layoutPhase.isSaving, state.layout != layout, !isSavedNow {
        effects.append(.layout(.scheduleSave))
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
///
/// - Parameter quiet: The tabs that were finding their sessions again before the
///   action. What such a tab asks for once it is painted happened while the app was
///   closed: the tab is marked, and a launch makes no sound for it.
private nonisolated func soundOfTabThatStartedAsking(
    in state: WorkspacesState,
    askingBefore: [WorkspaceTab.ID: Attention],
    quiet: Set<WorkspaceTab.ID>
) -> WorkspacesEffect? {
    var loudest: (tab: WorkspaceTab.ID, attention: Attention)?

    for tab in state.allTabs {
        guard let attention = tab.attention, askingBefore[tab.id] != attention, !quiet.contains(tab.id) else {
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

/// What each tab asked for before the action, under the id it has after it. A tab that
/// moved to another workspace got a new id there, which the action's `moveSession`
/// effects tell: without them, the moved tab would look as if it had just started asking.
private nonisolated func followingMoves(
    _ attentions: [WorkspaceTab.ID: Attention],
    in effects: [WorkspacesEffect]
) -> [WorkspaceTab.ID: Attention] {
    var attentions = attentions

    for case .tabs(.moveSession(let old, let new)) in effects {
        attentions[new] = attentions.removeValue(forKey: old)
    }

    return attentions
}

private nonisolated func reduce(state: inout WorkspacesState, action: WorkspacesAction) -> [WorkspacesEffect] {
    switch action {
    case .windowAppeared:
        // Only the first time. Once the window has its content, it finds out whether to
        // offer Ghostty's settings.
        guard state.layoutPhase == .idle else {
            return []
        }

        let result = beginLayout(phase: &state.layoutPhase, keepingLayout: state.config.savesWindowState)

        // The machines are asked for first, so that they are known by the time the
        // saved layout is brought back: its answer is taken after theirs.
        return [.remotes(.load)] + follow(result, in: &state) + [.ghosttyImport(.check)]

    case .appWillQuit:
        // A session outlives the app, and is found again through the layout. With no
        // layout kept, nobody would find it: it ends with the app. That is decided
        // by where the layout was before this, so a second notice that the app
        // quits, which finds the saving over, ends nothing.
        let unclaimed = state.layoutPhase.keepsNoLayout ? endSessionsNobodyWouldFindAgain(in: state) : []

        return endLayout(phase: &state.layoutPhase, tabs: state.allTabs.map(\.id)).map(WorkspacesEffect.layout) + unclaimed

    case .layout(let action):
        let result = layoutReduce(phase: &state.layoutPhase, tabs: state.allTabs.map(\.id), action: action)

        return follow(result, in: &state)

    case .windowActivityChanged(let isActive):
        state.isWindowActive = isActive

        return []

    case .config(let action):
        let result = configReduce(config: &state.config, isDark: &state.isDark, action: action)
        let effects = result.effects.map(WorkspacesEffect.config)

        // The layout is saved for as long as the settings say so.
        state.layoutPhase = layoutPhase(state.layoutPhase, keepingLayout: state.config.savesWindowState)

        // Whoever asks for the settings again has the list of machines read again too.
        return result.wasAskedToReload ? effects + [.remotes(.load)] : effects

    case .remotes(let action):
        remotesReduce(remotes: &state.remotes, action: action)

        return []

    case .ghosttyImport(let action):
        let result = ghosttyImportReduce(phase: &state.ghosttyImport, action: action)
        let effects = result.effects.map(WorkspacesEffect.ghosttyImport)

        // The settings that were just copied are read at once.
        return result.didCopy ? effects + [.config(.load(isDark: state.isDark))] : effects

    case .claudeImport(let action):
        // The import is told about the tabs the window has now, before "Import" adds any.
        let result = claudeImportReduce(claudeImport: &state.claudeImport, ownTabs: state.allTabs, action: action)

        return result.effects.map(WorkspacesEffect.claudeImport) + addWorkspaces(resuming: result.imported, in: &state)

    case .addWorkspace:
        return addWorkspace(startingIn: nil, in: &state).effects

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
        var closeRequest: TabsCloseRequest?

        var effects = changeTabs(ofWorkspace: id, in: &state) { workspace, config in
            let result = tabsReduce(workspace: &workspace, config: config, action: action)

            closeRequest = result.closeRequest

            return result.effects
        }

        // The tabs close nothing on a request: the window asks first.
        if let closeRequest {
            effects += askBeforeClosing(CloseTarget(closeRequest), tabs: closeRequest.tabs, closing: state.closing)
                .map(WorkspacesEffect.closing)
        }

        return effects

    case .closing(let action):
        let result = closingReduce(closing: &state.closing, tabs: state.tabsThatEndWithTheApp, action: action)

        var effects = result.effects.map(WorkspacesEffect.closing)

        // Nothing runs in it, or the person said to close it anyway.
        if let target = result.toClose {
            effects += close(target, in: &state)
        }

        return effects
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

        return askBeforeClosing(.workspace(id), tabs: workspace.tabs.map(\.id), closing: state.closing)
            .map(WorkspacesEffect.closing)

    case .tabsDropped(let tabs):
        return moveTabs(tabs, to: id, in: &state)
    }
}

/// Moves tabs of other workspaces to the end of the target's strip, with their shells
/// running: from workspace to workspace in the order of the sidebar, and in the order of
/// the strip within each. A workspace that is left without tabs is closed or kept as when
/// its last tab closes. The target keeps its selected tab, and the window keeps the
/// workspace it shows.
///
/// Nothing moves while a question about closing is open, nor to a workspace that is gone.
/// A tab that is in the target already, or gone, is left where it is.
private nonisolated func moveTabs(
    _ ids: [WorkspaceTab.ID],
    to target: Workspace.ID,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    guard state.workspaces[id: target] != nil, state.closing.confirmation == nil else {
        return []
    }

    let moving = Set(ids).filter { $0.workspace != target }
    let sourceIDs = Set(moving.map(\.workspace))
    let sources = state.workspaces.map(\.id).filter(sourceIDs.contains)

    var taken: [WorkspaceTab] = []
    var effects: [WorkspacesEffect] = []

    for source in sources {
        effects += changeTabs(ofWorkspace: source, in: &state) { workspace, _ in
            let result = takeTabs(moving, from: &workspace)

            taken += result.tabs

            return result.effects
        }
    }

    // A source that closed with its last tab may have moved the target in the list.
    guard !taken.isEmpty, let index = state.workspaces.firstIndex(id: target) else {
        return effects
    }

    return effects + receiveTabs(taken, in: &state.workspaces[index], config: state.config).map(WorkspacesEffect.tabs)
}

/// Gives the keyboard to the terminal of the selected tab in the selected workspace,
/// for example after a rename field went away.
private nonisolated func focusTerminalInFront(in state: WorkspacesState) -> [WorkspacesEffect] {
    guard let tab = state.selectedWorkspace?.selectedTab else {
        return []
    }

    return [.tabs(.focusTerminal(tab))]
}

/// Carries the layout's effects, and does to the workspaces what the layout's reducer
/// handed back: it knows where the window is with reading and saving, and the
/// workspaces are the window's.
private nonisolated func follow(
    _ result: (effects: [LayoutEffect], step: LayoutStep?),
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    let effects = result.effects.map(WorkspacesEffect.layout)

    switch result.step {
    case .restore(let layout):
        return effects + restore(layout, in: &state)

    case .startEmpty:
        return effects + addWorkspace(startingIn: nil, in: &state).effects

    case .save(let directories):
        setDirectories(directories, in: &state)

        return effects + [.layout(.save(state.layout))]

    case nil:
        return effects
    }
}

/// Brings back the saved workspaces. A tab that was saved with the session it ran in
/// is connected to that session again, which paints it as it is now. Whether the
/// session is still there is found out then, and a tab whose session is gone gets a
/// fresh shell after all: see `tabsReduce`. Every other tab gets a fresh shell, and
/// one that had a Claude Code session running gets it back in that shell, once it is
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

        let asked = claudeImportReduce(claudeImport: &state.claudeImport, ownTabs: state.allTabs, action: .firstLaunch)

        return effects + asked.effects.map(WorkspacesEffect.claudeImport)
    }

    guard !layout.workspaces.isEmpty else {
        return addWorkspace(startingIn: nil, in: &state).effects
    }

    let workspaces = layout.workspaces.map {
        Workspace(
            saved: $0,
            withDirectories: state.config.restoresTabDirectories,
            withClaudeSessions: state.config.restoresClaudeSessions,
            behindRelay: state.config.usesRelay
        )
    }
    let selected = workspaces.first { $0.id == layout.selection } ?? workspaces.first

    state.workspaces = workspaces
    state.selection = selected?.id

    // A counter that is behind an id in use would hand that id out a second time.
    state.createdCount = max(state.createdCount, workspaces.map(\.id).max() ?? 0)

    return state.allTabs.flatMap { tab -> [WorkspacesEffect] in
        // Whatever ran in the tab runs there still, if the session does: nothing is
        // resumed. A session that is gone is replaced when that is known.
        if let session = tab.relay?.session {
            return [.tabs(.rejoinSession(tab.id, session))]
        }

        guard let session = tab.claudeSession else {
            return [.tabs(.startSession(tab.id, tab.shellKind))]
        }

        return [.tabs(.startSession(tab.id, tab.shellKind)), .tabs(.checkClaudeSession(tab.id, session))]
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

    let effects = addTab(to: &workspace, directory: directory, behindRelay: state.config.usesRelay)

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

/// Changes the tabs of one workspace, and sees to what the change means for the window.
/// A workspace that is gone is left alone.
///
/// This is the one place a workspace follows its last tab out, so that every way a tab
/// goes away comes through it: closed by the person, left by its shell, or moved to
/// another workspace. And a tab that went away while a question about closing it is
/// open takes the question along.
///
/// - Parameter change: Changes the workspace, with the settings to read, and returns
///   the tabs' effects.
private nonisolated func changeTabs(
    ofWorkspace id: Workspace.ID,
    in state: inout WorkspacesState,
    _ change: (inout Workspace, Config) -> [TabsEffect]
) -> [WorkspacesEffect] {
    guard let index = state.workspaces.firstIndex(id: id) else {
        return []
    }

    let hadTabs = !state.workspaces[index].tabs.isEmpty

    var effects = change(&state.workspaces[index], state.config).map(WorkspacesEffect.tabs)

    if hadTabs, state.workspaces[index].tabs.isEmpty, closesWhenEmpty(in: state) {
        effects += closeWorkspace(id, in: &state)
    }

    return effects + withdrawQuestionAboutWhatIsGone(in: &state)
}

/// Closes the target without asking: nothing runs in it, or the person said to close
/// it anyway. No action does this, so that nothing closes without the question.
/// Quitting closes nothing here: the app quits itself.
private nonisolated func close(_ target: CloseTarget, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    switch target {
    case .tab(let tab):
        return changeTabs(ofWorkspace: tab.workspace, in: &state) { workspace, _ in
            closeTabs([tab], keeping: nil, in: &workspace)
        }

    case .tabs(let tabs, let kept):
        return changeTabs(ofWorkspace: kept.workspace, in: &state) { workspace, _ in
            closeTabs(tabs, keeping: kept, in: &workspace)
        }

    case .workspace(let id):
        return closeWorkspace(id, in: &state)

    case .app:
        return []
    }
}

/// Takes a workspace out of the window and ends the shells of its tabs. The selection
/// moves on if it was on that workspace.
private nonisolated func closeWorkspace(_ id: Workspace.ID, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    let closed = state.workspaces.filter { $0.id == id }

    state.selection = state.workspaces.remove(id: id, selection: state.selection)

    return endSessions(of: closed) + withdrawQuestionAboutWhatIsGone(in: &state)
}

/// Drops an open question about closing what is no longer in the window.
private nonisolated func withdrawQuestionAboutWhatIsGone(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    withdrawQuestion(aboutWhatIsGoneFrom: state.workspaces, closing: &state.closing).map(WorkspacesEffect.closing)
}

/// The effects that end the session of every tab in the given workspaces.
private nonisolated func endSessions(of workspaces: [Workspace]) -> [WorkspacesEffect] {
    workspaces.flatMap(\.tabs).flatMap(endSession(of:)).map(WorkspacesEffect.tabs)
}

/// The effects that end, by its process, every session of the window that nobody
/// would find again once the app is gone.
private nonisolated func endSessionsNobodyWouldFindAgain(in state: WorkspacesState) -> [WorkspacesEffect] {
    state.allTabs.compactMap { tab in
        guard let session = tab.relay?.sessionNobodyWouldFindAgain else {
            return nil
        }

        return .tabs(.endSessionNow(tab.id, session))
    }
}
