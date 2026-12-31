//
//  WorkspacesReducer.swift
//  Zutto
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
/// did while the app was closed, nor a catalog's tab for what its agent tells in a
/// snapshot or right after the window subscribed: see `takeAgentReports`.
///
/// Whatever the action did, a program's clipboard question follows its tab: see
/// `followClipboards(settingsBefore:readsBefore:moved:)`. A tab with a question waiting
/// asks for attention as a program that needs input does.
///
/// Whatever the action did, the workspace and tabs selected afterwards are noted, for
/// the selection to return to when the selected one closes: see `noteSelections(movedBy:)`.
///
/// Whatever the action did, the sheet or alert that is up afterwards is noted, and stays
/// up while there is something for it: see `followSheets()`.
///
/// Whatever the action did, the time the person spends in the directory in front
/// counts for the recent directories: see `followDirectoryInFront`.
///
/// Whatever the action did, this Mac is looked at while there is an agent to tell of it, and
/// at once when something changed that it is told: see `followMacFacts(wasThereOne:)`.
///
/// Whatever the action did, the app quits only once the agents that answer were told that it
/// does: see `sayGoodbyeBeforeQuitting(_:)`.
///
/// Whatever the action did, the tab in front, when it is a catalog's and not attached
/// yet, is attached: see `attachShownTabsOfCatalog`.
///
/// Whatever the action did, a workspace that got selected in a group of the sidebar
/// that was collapsed has the group expanded, and the folders it is in too, as have the
/// collapsed folders the selected workspace was moved into: see
/// `expandGroupOfNewSelection` and `expandFoldersOfSelection`.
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
    // A catalog's tab that attaches is heard all the same: its status is its agent's.
    let comingBack = state.tabsFindingTheirSessions.filter { state.workspaces[id: $0.workspace]?.catalog == nil }
    let reportsAreQuiet = state.reportsAreQuiet(action)
    let selectedBefore = state.selection
    let collapsedBefore = state.collapsedSections
    let collapsedFoldersBefore = state.collapsedFolders
    let foldersOfSelectionBefore = state.selectedWorkspace.map(state.foldersAbove) ?? []
    let clipboardBefore = (read: state.config.clipboardRead, write: state.config.clipboardWrite)
    let readsBefore = state.waitingClipboardReads
    let focusedBefore = state.focusedTab
    let shownBefore = state.shownTabs
    let wasThereAnAgentToTell = state.isThereAnAgentToTell
    var keyboardIsThere = false

    var effects = reduce(state: &state, action: action, keyboardIsThere: &keyboardIsThere)

    effects = state.sayGoodbyeBeforeQuitting(effects) + state.followGoodbye(after: action)

    state.forgetStaleSplitResize()
    state.forgetRenamePopoversOffScreen()

    state.followAgentUpdateNotice()

    // The focus moved within an entry that stays on screen, by a key, a pane that
    // closed, a click on a note or a new pane: no view lands to take the keyboard, so
    // the focused pane is given it, or, with no terminal in the window yet, taken from
    // the pane that has it. A view that took the keyboard itself, a terminal or a find
    // bar the person clicked, keeps it.
    if let focused = state.focusedTab, focused != focusedBefore, !keyboardIsThere, !Set(shownBefore).isDisjoint(with: state.shownTabs) {
        effects.append(.tabs(.focusTerminal(focused)))
    }

    effects += state.attachShownTabsOfCatalog()
    effects = state.attachingOnMachines(effects)

    expandGroupOfNewSelection(in: &state, selectedBefore: selectedBefore, collapsedBefore: collapsedBefore)
    state.expandFoldersOfSelection(selectedBefore: selectedBefore, foldersBefore: foldersOfSelectionBefore, collapsedBefore: collapsedFoldersBefore)
    attendToTabsInSight(in: &state)
    state.noteSelections(movedBy: effects)
    effects += state.followImagePasteNotes()
    effects += state.followDirectoryInFront()
    effects += state.followMacFacts(wasThereOne: wasThereAnAgentToTell)

    // First, so that a reply reaches a session before the action's own effects end it
    // or let go of it.
    let moved = Set(effects.compactMap { effect -> WorkspaceTab.ID? in
        if case .tabs(.moveSession(let old, _)) = effect { old } else { nil }
    })

    effects = state.followClipboards(settingsBefore: clipboardBefore, readsBefore: readsBefore, moved: moved) + effects

    // After the clipboards, whose question is one of the sheets.
    state.followSheets()

    let asked = followingMoves(askingBefore, in: effects)

    // What a catalog's agent told of what happened while the window did not hear
    // is no sound either.
    let quiet = reportsAreQuiet ? comingBack.union(state.allTabs.map(\.id)) : comingBack

    if let sound = soundOfTabThatStartedAsking(in: state, askingBefore: asked, quiet: quiet) {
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

/// Expands the group of the sidebar a workspace is in that got selected while the
/// group was collapsed, so that the selection never moves to where the person cannot
/// see it: a new workspace on a machine whose group is collapsed, the next workspace
/// in the sidebar, the one that takes the place of a workspace that closed.
///
/// It runs after every action, so it does not matter how the workspace got selected.
/// A group that the action itself collapsed stays collapsed: the one the person
/// collapses around the selected workspace, where the selection does not change, and
/// the ones that come back collapsed from the last launch.
///
/// - Parameters:
///   - selectedBefore: The workspace that was selected before the action.
///   - collapsedBefore: The groups that were collapsed before the action.
private nonisolated func expandGroupOfNewSelection(
    in state: inout WorkspacesState,
    selectedBefore: Workspace.ID?,
    collapsedBefore: Set<SidebarSection.ID>
) {
    guard state.selection != selectedBefore, let selected = state.selectedWorkspace else {
        return
    }

    let group = SidebarSection.ID(machine: selected.machine)

    guard collapsedBefore.contains(group) else {
        return
    }

    state.collapsedSections.remove(group)
}

/// Takes the attention mark off the tabs the person is looking at, every pane on
/// screen, when seeing a tab answers it: its program finished or failed. A program
/// that needs input keeps its mark there, because it goes on waiting.
///
/// It runs after every action, so it does not matter how the tab came in front, by
/// being selected or because another tab or workspace closed, nor whether it was in
/// front already when its program asked.
private nonisolated func attendToTabsInSight(in state: inout WorkspacesState) {
    guard let workspace = state.selectedIndex else {
        return
    }

    for inSight in state.tabsInSight {
        guard let tab = state.workspaces[workspace].tabs.firstIndex(id: inSight) else {
            continue
        }

        if state.workspaces[workspace].tabs[tab].attention?.endsWhenSeen == true {
            state.workspaces[workspace].tabs[tab].outcomeWasSeen = true
        }
    }
}

/// The sound for the tab that asks for attention now and did not before the action, or
/// asked for another reason. Of several such tabs the one with the most urgent reason
/// is heard, for all of them. `nil` when no tab started asking, or the settings give
/// that reason no sound.
///
/// The tabs the person is looking at, every pane on screen, are heard too, unless the
/// settings keep them quiet.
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
    let inSight = state.tabsInSight

    for tab in state.allTabs {
        guard let attention = tab.attention, askingBefore[tab.id] != attention, !quiet.contains(tab.id) else {
            continue
        }

        guard state.config.soundsInFocusedTab || !inSight.contains(tab.id) else {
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

/// A look at where Zutto's daemon stands, in a window that mirrors this Mac's
/// catalog. Whoever uses the old view has nothing asked of the system about a launch
/// agent.
private nonisolated func daemonCheck(in state: WorkspacesState) -> [WorkspacesEffect] {
    state.usesCatalogOnThisMac ? [.daemon(.check)] : []
}

/// - Parameter keyboardIsThere: Set when a view of the focused pane took the keyboard
///   itself, which the window then does not give it (`tabsReduce`).
private nonisolated func reduce(
    state: inout WorkspacesState,
    action: WorkspacesAction,
    keyboardIsThere: inout Bool
) -> [WorkspacesEffect] {
    switch action {
    case .windowAppeared:
        // Only the first time. Once the window has its content, it finds out whether to
        // offer Ghostty's settings.
        guard state.layoutPhase == .idle else {
            return []
        }

        let result = beginLayout(phase: &state.layoutPhase, keepingLayout: state.config.savesWindowState)

        // A size in the config wins over the one the window was last left at, as in Ghostty.
        state.windowGridToApply = state.config.windowGrid

        // With `background-sessions` this Mac's workspaces are its agent's, which is
        // connected to first.
        let catalog = state.config.usesBackgroundSessions ? beginCatalog(of: .thisMac, in: &state.catalog).map(WorkspacesEffect.catalog) : []

        // The machines are asked for first, so that they are known by the time the
        // saved layout is brought back: its answer is taken after theirs. The
        // daemon is looked at before any tab asks it for a session, so that one an
        // update of the app left behind is replaced first. The copies of the agent
        // that are of no use any more are taken away at every launch, whatever this
        // one uses. The recent directories are read after the machines, as those of
        // a machine that is not listed any more go.
        return [.remotes(.load)] + daemonCheck(in: state) + catalog + follow(result, in: &state) + [.ghosttyImport(.check), .claudeSkill(.checkAtLaunch), .daemon(.cleanUp(keepsLoginJob: state.config.usesBackgroundSessions)), .recentDirectories(.load)]

    case .endEverythingRequested:
        return state.requestEndingEverything()

    case .renewSessionsRequested:
        return state.requestRenewal()

    case .appWillQuit:
        // A session outlives the app, and is found again through the layout. With no
        // layout kept, nobody would find it: it ends with the app. That is decided
        // by where the layout was before this, so a second notice that the app
        // quits, which finds the saving over, ends nothing. The shared connections
        // to the machines end with the app at the first notice, also one still being
        // made: left running, one is the app's own process, and keeps it in the Dock.
        let isFirstNotice = state.layoutPhase != .closing && state.layoutPhase != .closed
        let unclaimed = state.layoutPhase.keepsNoLayout ? endSessionsNobodyWouldFindAgain(in: state) : []
        let connections: [WorkspacesEffect] = isFirstNotice ? [.remotes(.disconnectAll)] : []
        let agents: [WorkspacesEffect] = isFirstNotice ? state.catalog.machines.keys.map { .catalog(.disconnect($0)) } : []
        let settings = writeDrafts(in: &state.settings).map(WorkspacesEffect.settings)

        return settings + endLayout(phase: &state.layoutPhase, tabs: state.allTabs.map(\.id)).map(WorkspacesEffect.layout) + unclaimed + connections + agents

    case .layout(let action):
        let result = layoutReduce(phase: &state.layoutPhase, tabs: state.allTabs.map(\.id), action: action)

        return follow(result, in: &state)

    case .windowSized:
        state.windowGridToApply = nil

        return []

    case .splitResized(let split, let path, let ratio):
        state.resizeSplit(split, at: path, to: ratio)

        return []

    case .splitResizeEnded:
        return state.endSplitResize()

    case .windowKeyChanged(let isKey):
        state.isWindowKey = isKey

        // The person went back from another window.
        if isKey {
            state.frontWindow = .own
        }

        return []

    case .windowCovered(let isCovered):
        state.isWindowCovered = isCovered

        return []

    case .windowMinimized(let isMinimized):
        state.isWindowMinimized = isMinimized

        if state.frontWindow == .own || state.frontWindow == nil {
            state.frontWindow = state.frontWindowOnceClosed
        }

        return []

    case .otherWindowInFront(true):
        state.frontWindow = .other

        return []

    // Whichever takes the keyboard next says so.
    case .otherWindowInFront(false):
        if state.frontWindow == .other {
            state.frontWindow = state.frontWindowOnceClosed
        }

        return []

    case .otherWindowCloseRequested:
        return state.frontWindow == .other ? [.closing(.closeOtherWindow)] : []

    case .agentUpdateNoticeDismissed:
        state.dismissAgentUpdateNotice()

        return []

    case .windowActivityChanged(let isActive):
        state.isWindowActive = isActive

        // The daemon may have come or gone while the person was elsewhere.
        return isActive ? daemonCheck(in: state) : []

    case .daemon(.leftoversFound(let leftovers)):
        return state.ask(endingEverythingWith: leftovers)

    case .daemon(.everythingEnded(let left)):
        return state.quitAfterEndingEverything(left: left)

    case .daemon(let action):
        let effects = daemonReduce(standing: &state.daemon, action: action).map(WorkspacesEffect.daemon)

        // An agent that was not reached is tried again once its daemon runs.
        guard state.daemon == .daemon else {
            return effects
        }

        return effects + follow(catalogReduce(catalog: &state.catalog, action: .retry(.thisMac)), in: &state)

    case .catalog(let action):
        let before = state.catalog.machines[action.machine]?.view
        let fromBeforeAnUpdate = state.catalog.machines[.thisMac]?.sessionsLeftFromBeforeAnUpdate ?? []
        let wasEndingEverything = state.endingEverything != nil
        let changes = catalogReduce(catalog: &state.catalog, action: action)

        if case .replied(let machine, let reply) = action {
            state.takeAnswerToFacts(reply, from: machine)
        }

        state.noteAgentUpdate(after: action)
        state.withdrawOutdatedRemotesQuestion()
        var effects = state.letRestartedSessionsBack(on: action.machine, before: before) + follow(changes, in: &state) + state.followEndingEverything(after: action)

        // The last of this Mac's sessions from before an update was started again, or
        // went, and the agent's facts say so of each, whenever they come: the copy
        // they ran from is of no use any more, and is taken away now, not at the next
        // launch. Not while every session is being ended, which takes the login jobs
        // away itself and quits. This Mac's catalog is the window's, so its agent
        // keeps its login job.
        let cleanUpDue = state.catalog.machines[.thisMac]?.dueCleanUp(afterSessionsFromBeforeAnUpdate: fromBeforeAnUpdate) == true

        if cleanUpDue, !wasEndingEverything, state.endingEverything == nil {
            effects.append(.daemon(.cleanUp(keepsLoginJob: true)))
        }

        // The person asked to try this Mac's agent again: whatever keeps it from
        // running is tried again too.
        return changes.retried && action.machine == .thisMac ? effects + [.daemon(.prepare)] : effects

    case .reattachDue(let tab):
        return state.attachTabWhoseWaitIsOver(tab)

    // Said where the person asked for it.
    case .config(.openFailed(let message)) where state.frontWindow == .settings:
        state.settings.failure = message

        return []

    case .remotes(.writeFailed(let message)) where state.frontWindow == .settings:
        state.settings.failure = message

        return [.remotes(.load)]

    case .settings(let action):
        let result = settingsReduce(settings: &state.settings, action: action, keybindings: state.config.keybindings)
        let effects = result.effects.map(WorkspacesEffect.settings)

        if case .windowKeyChanged(isKey: true) = action {
            state.frontWindow = .settings
        }

        // A question nobody answered goes with the pane it was asked in.
        if action == .paneLeft || action == .windowClosed, state.remotes.question?.isInSettings == true {
            state.remotes.question = nil
        }

        if action == .windowClosed, state.frontWindow == .settings {
            state.frontWindow = state.frontWindowOnceClosed
        }

        // What was changed counts at once, but for what is written as the app quits.
        guard result.didWrite, state.layoutPhase != .closing, state.layoutPhase != .closed else {
            return effects
        }

        return effects + [.config(.load(isDark: state.isDark))]

    case .config(let action):
        let resumedClaude = state.config.restoresClaudeSessions
        let shellIntegration = state.config.shellIntegration
        let programs = state.config.restoredPrograms
        let couldNotBeRead = state.config.couldNotBeRead
        let result = configReduce(config: &state.config, isDark: &state.isDark, openFailure: &state.configOpenFailure, action: action)
        var effects = result.effects.map(WorkspacesEffect.config)

        // A config that is read again after one that could not be: the agents were
        // told nothing of it meanwhile, so they are told now, changed or not.
        let isReadAgain = couldNotBeRead && !state.config.couldNotBeRead

        // This Mac's agent has the settings for what it starts by itself: whether a
        // session it starts again brings Claude Code back, which programs come back
        // with it, and how every shell starts.
        let toldAgent = state.config.restoresClaudeSessions != resumedClaude || state.config.shellIntegration != shellIntegration
            || state.config.restoredPrograms != programs || isReadAgain

        if toldAgent, state.catalog.machines[.thisMac]?.phase == .ready {
            effects.append(.catalog(.send(.thisMac, MachineCatalog.settings(of: state.config, colors: state.windowColors))))
        }

        // A Linux machine has no Zutto of its own to say how its shells start, or
        // which programs come back: each is told alone, as it changed alone.
        if state.config.shellIntegration != shellIntegration || isReadAgain {
            effects += state.tellLinuxMachinesHowShellsStart()
        }

        if state.config.restoredPrograms != programs || isReadAgain {
            effects += state.tellLinuxMachinesThePrograms()
        }

        // The layout is saved for as long as the settings say so.
        state.layoutPhase = layoutPhase(state.layoutPhase, keepingLayout: state.config.savesWindowState)

        // The updater starts with the first settings read from the file, and is told
        // them again when they changed. An appearance changed before the file is read.
        if case .loaded = action {
            effects += state.followUpdateSettings()
        }

        // Whoever asks for the settings again has the list of machines read again too.
        return result.wasAskedToReload ? effects + [.remotes(.load)] : effects

    case .colorsApplied(let colors):
        return state.takeColorsInEffect(colors)

    case .presence(let action):
        return state.takePresence(action)

    case .imagePaste(let action):
        return imagePasteReduce(state: &state.imagePaste, action: action, context: state.imagePasteContext(of: action.tab))
            .map(WorkspacesEffect.imagePaste)

    case .clipboard(let action):
        return state.reduceClipboard(action)

    case .updates(let action):
        return updatesReduce(updates: &state.updates, action: action).map(WorkspacesEffect.updates)

    case .remotes(.changed(let edit)):
        return state.changeMachines(edit, isInSettings: true)

    case .remotes(let action):
        let before = state.remotes.machines
        let changes = remotesReduce(remotes: &state.remotes, action: action)

        state.withdrawOutdatedRemotesQuestion()

        let recents = state.recentDirectories.followMachines(from: before, to: state.remotes)

        return changes.effects.map(WorkspacesEffect.remotes)
            + follow((changes.gone, changes.back), in: &state)
            + recents.map(WorkspacesEffect.recentDirectories)

    // Behind another sheet or an alert the panel would be lost.
    case .recentDirectories(.chooseRequested) where !state.canChooseDirectory:
        return []

    case .recentDirectories(let action):
        let wasChoosing = state.recentDirectories.isChoosing
        let result = recentDirectoriesReduce(recents: &state.recentDirectories, action: action)

        // What was read may be on a machine that is not listed any more.
        let followed = state.recentDirectories.followMachines(from: state.remotes.machines, to: state.remotes)
        var effects = (result.effects + followed).map(WorkspacesEffect.recentDirectories)

        // The old view's tab keeps the directory it was asked for until its shell runs
        // something, also when the shell started at home because that one is gone.
        if let listed = result.listed, listed.machine == nil, !state.usesCatalogOnThisMac {
            effects.append(.recentDirectories(.lookFor(listed)))
        }

        // The panel went, and the keyboard goes back.
        if wasChoosing, !state.recentDirectories.isChoosing {
            effects += focusTerminalInFront(in: state)
        }

        guard let directory = result.chosen else {
            return effects
        }

        return effects + addWorkspace(inRecent: directory, in: &state)

    case .ghosttyImport(let action):
        let result = ghosttyImportReduce(phase: &state.ghosttyImport, action: action)
        let effects = result.effects.map(WorkspacesEffect.ghosttyImport)

        // The settings that were just copied are read at once.
        return result.didCopy ? effects + [.config(.load(isDark: state.isDark))] : effects

    case .claudeSkill(let action):
        // Another offer of this launch has the skill's wait for a later one.
        let otherOfferIsMade = state.ghosttyImport != .idle || state.claudeImportOfferDue || state.claudeImport != nil
        let result = claudeSkillReduce(phase: &state.claudeSkill, action: action, otherOfferIsMade: otherOfferIsMade)
        let effects = result.effects.map(WorkspacesEffect.claudeSkill)

        guard let tab = result.tab else {
            return effects
        }

        return effects + openTabOnThisMac(in: tab.folder, entering: tab.line, in: &state)

    case .claudeImport(let action):
        // This Mac's agent lists the sessions, and resumes those brought over.
        guard !state.usesCatalogOnThisMac else {
            return state.importClaudeSessionsThroughAgent(action)
        }

        // The import is told about the tabs the window has now, before "Import" adds any.
        let result = claudeImportReduce(claudeImport: &state.claudeImport, ownTabs: state.allTabs, action: action)

        return result.effects.map(WorkspacesEffect.claudeImport) + addWorkspaces(resuming: result.imported, in: &state)

    case .addWorkspace:
        return addWorkspaceWhereSelected(in: &state)

    case .newWorkspaceDirectoryChecked(let directory, let tab):
        // A shell that cannot say where it is yet, as one just started, leaves the
        // directory the tab is known to be in.
        let known = state.workspaces[id: tab.workspace]?.tabs[id: tab]?.directory

        return addWorkspaceOnThisMac(startingIn: directory ?? known, in: &state)

    case .selectWorkspace(let id):
        state.selection = id

        return []

    // The two step through the workspaces that are in sight, in the order the
    // sidebar lists them.
    case .selectNextWorkspace:
        state.selection = state.shownWorkspaces.id(steppingFrom: state.selection, by: 1)

        return []

    case .selectPreviousWorkspace:
        state.selection = state.shownWorkspaces.id(steppingFrom: state.selection, by: -1)

        return []

    case .toggleSidebar:
        state.isSidebarHidden.toggle()

        return []

    case .setSidebarHidden(let isHidden):
        state.isSidebarHidden = isHidden

        return []

    case .setAsideNoteDismissed:
        state.showsSetAsideNote = false

        return []

    case .sidebarItemsMoved(let ids, let place):
        return moveSidebarItems(ids, to: place, in: &state)

    case .workspace(let id, let action):
        return apply(action, toWorkspace: id, in: &state)

    case .machine(let section, let action):
        return apply(action, toMachineOf: section, in: &state)

    case .folder(let id, let action):
        return apply(action, toFolder: id, in: &state)

    case .newFolderNamed(let name):
        guard let prompt = state.newFolderPrompt else {
            return []
        }

        state.newFolderPrompt = nil

        return state.askForNewFolder(named: name, in: prompt.section, moving: prompt.workspace) + focusTerminalInFront(in: state)

    case .newFolderCancelled:
        guard state.newFolderPrompt != nil else {
            return []
        }

        state.newFolderPrompt = nil

        return focusTerminalInFront(in: state)

    // A rename popover has the keyboard while it is up, which the pointer does not
    // take from it (`focusFollowsPointer(into:)`): SwiftUI's popover leaves the
    // window key.
    case .tabs(.tab(let tab, .renameBegan), _):
        state.renamePopoverBegan(for: .tab(tab))

        return []

    case .tabs(let action, let id):
        if case .tab(let tab, .renameEnded) = action {
            state.renamePopoverEnded(for: .tab(tab))
        }

        // The pointer focuses a pane only when the settings say so and nothing else
        // holds the keyboard.
        if case .tab(let tab, .pointerMoved) = action, !state.focusFollowsPointer(into: tab) {
            return []
        }

        // A tab that waits for its machine is tried again with its machine.
        if case .tab(let tab, .reconnect) = action, let machine = state.reconnectingMachine(of: tab) {
            return follow(catalogReduce(catalog: &state.catalog, action: .retry(machine)), in: &state)
        }

        // A catalog's session is started again by its agent.
        if case .tab(let tab, .startAgain) = action {
            return state.restartCatalogTab(tab)
        }

        // A tab another Zutto took is taken back by the window, which knows whether
        // its attach can start now: taking back is for that attach alone.
        if case .tab(let tab, .reconnect) = action, state.isTakenByAnotherZutto(tab) {
            let attachesNow = state.attachesWhenShown(tab)

            return changeTabs(ofWorkspace: id, in: &state) { workspace, _, host in
                takeBack(tab: tab, in: &workspace, host: host, attachesNow: attachesNow)
            }
        }

        var closeRequest: TabsCloseRequest?
        var catalogChange: CatalogTabChange?
        var tookKeyboard = false

        var effects = changeTabs(ofWorkspace: id, in: &state) { workspace, config, host in
            let result = tabsReduce(workspace: &workspace, config: config, host: host, action: action)

            closeRequest = result.closeRequest
            catalogChange = result.catalogChange
            tookKeyboard = result.keyboardIsThere

            return result.effects
        }

        keyboardIsThere = tookKeyboard

        if let catalogChange {
            effects += state.askForCatalogTabChange(catalogChange, in: id)
        }

        // The tabs close nothing on a request: the window asks first.
        if let closeRequest {
            effects += askBeforeClosing(
                CloseTarget(closeRequest),
                tabs: closeRequest.tabs,
                unseen: state.unseenCatalogTabs(closeRequest.tabs),
                known: state.programsInFront(of: closeRequest.tabs),
                closing: state.closing
            )
                .map(WorkspacesEffect.closing)
        }

        return effects

    // A quit that is not the Mac's own waits for every session to be ended.
    case .closing(.quitRequested(isSystemShutdown: false)) where state.endingEverything?.isUnderWay == true:
        return [.closing(.answerQuit(false))]

    case .closing(let action):
        let result = closingReduce(closing: &state.closing, tabs: state.tabsThatEndWithTheApp, panes: state.panesOfSplits, action: action)

        var effects = result.effects.map(WorkspacesEffect.closing)

        // The person said yes to ending every session, or no; or the Mac logs out.
        if result.toClose?.isEverything == true {
            return effects + state.endEverything(alsoLeftovers: action == .confirmedWithLeftovers)
        }

        // The person said yes to starting this Mac's sessions from before an update
        // again.
        if let target = result.toClose, target.isRenewal {
            return effects + state.renewSessions(target)
        }

        state.endingEverything = state.endingEverything.flatMap { $0.after(action, closing: state.closing) }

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
    // How a catalog's workspace is named and looks is the agent's, which the window asks.
    if state.workspaces[id: id]?.catalog != nil, let change = action.catalogChange {
        return state.askToChangeCatalogWorkspace(id, change)
    }

    switch action {
    case .rename(let name):
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        state.workspaces[id: id]?.name = name.isEmpty ? nil : name

        return []

    case .renameBegan:
        state.renamePopoverBegan(for: .workspace(id))

        return []

    case .renameEnded:
        state.renamePopoverEnded(for: .workspace(id))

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

        let tabs = workspace.tabs.map(\.id)

        return askBeforeClosing(
            .workspace(id),
            tabs: tabs,
            unseen: state.unseenCatalogTabs(tabs),
            known: state.programsInFront(of: tabs),
            closing: state.closing
        )
            .map(WorkspacesEffect.closing)

    case .tabsDropped(let tabs):
        return moveTabs(tabs, to: id, in: &state)

    // The menu that was chosen from gave the keyboard to the sidebar.
    case .moveToFolder(let folder):
        return state.askToMoveCatalogWorkspace(id, toFolder: folder) + focusTerminalInFront(in: state)

    case .removeFromFolder:
        return state.askToTakeOutOfFolder(id) + focusTerminalInFront(in: state)

    case .moveToNewFolderRequested:
        guard let workspace = state.workspaces[id: id] else {
            return []
        }

        state.askForNewFolderName(in: SidebarSection.ID(machine: workspace.machine), moving: id)

        return []
    }
}

/// What the person did to one folder, on its row in the sidebar. A folder that is gone
/// by then is left alone, but for its rename popover, which is counted and gives the
/// keyboard back all the same: one whose folder went is forgotten after the action.
private nonisolated func apply(
    _ action: FolderAction,
    toFolder id: WorkspaceFolder.ID,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    switch action {
    case .renameBegan:
        state.renamePopoverBegan(for: .folder(id))

        return []

    case .renameEnded:
        state.renamePopoverEnded(for: .folder(id))

        return focusTerminalInFront(in: state)

    default:
        break
    }

    guard state.folders[id: id] != nil else {
        return []
    }

    switch action {
    case .setExpanded(let isExpanded):
        state.setFolder(id, expanded: isExpanded)

        // The click on the row gave the keyboard to the sidebar, and selected no
        // workspace whose terminal would take it back.
        return focusTerminalInFront(in: state)

    case .rename(let name):
        return state.askToRenameFolder(id, to: name)

    // Counted above, whether the folder is there or not.
    case .renameBegan, .renameEnded:
        return []

    case .newWorkspace:
        return state.askForCatalogWorkspace(on: id.machine, directory: state.directoryForNewWorkspace(in: id), inFolder: id.folder)

    // The menu that was chosen from gave the keyboard to the sidebar; after VoiceOver's
    // action the folder is gone, and VoiceOver goes with the keyboard to the terminal.
    case .delete:
        return state.askToDeleteFolder(id) + focusTerminalInFront(in: state)

    case .moveUp(let origin):
        return state.askToMoveFolder(id, by: -1) + keyboardBack(after: origin, in: state)

    case .moveDown(let origin):
        return state.askToMoveFolder(id, by: 1) + keyboardBack(after: origin, in: state)
    }
}

/// Gives the keyboard back to the terminal after a folder's menu, which took it for the
/// sidebar, and not after VoiceOver's action, whose cursor would follow it away from the
/// folder.
private nonisolated func keyboardBack(after origin: FolderActionOrigin, in state: WorkspacesState) -> [WorkspacesEffect] {
    origin == .menu ? focusTerminalInFront(in: state) : []
}

/// Moves tabs of other workspaces to the end of the target's strip, with their shells
/// running: from workspace to workspace in the order of the sidebar, and in the order of
/// the strip within each. A workspace that is left without tabs is closed or kept as when
/// its last tab closes. The target keeps its selected tab, and the window keeps the
/// workspace it shows.
///
/// Nothing moves while a question about closing is open, nor to a workspace that is gone.
/// A tab that is in the target already, or gone, is left where it is.
///
/// A tab is a session on its workspace's machine, and stays there: one from a
/// workspace on another machine than the target's, or of a catalog, is left where it
/// is.
private nonisolated func moveTabs(
    _ ids: [WorkspaceTab.ID],
    to target: Workspace.ID,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    guard let targetWorkspace = state.workspaces[id: target], state.closing.confirmation == nil else {
        return []
    }

    // A catalog's tab moves through the agent, from another workspace of the catalog.
    guard targetWorkspace.catalog == nil else {
        return moveCatalogTabs(ids, to: target, in: &state)
    }

    let moving = Set(ids).filter { id in
        let source = state.workspaces[id: id.workspace]

        return id.workspace != target && source?.machine == targetWorkspace.machine && source?.catalog == nil
    }
    let sourceIDs = Set(moving.map(\.workspace))
    let sources = state.workspaces.map(\.id).filter(sourceIDs.contains)

    var taken: [WorkspaceTab] = []
    var effects: [WorkspacesEffect] = []

    for source in sources {
        effects += changeTabs(ofWorkspace: source, in: &state) { workspace, _, _ in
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

/// Asks for tabs of a catalog's workspaces to move to the end of another of the same
/// catalog, and shows them there. A workspace they leave without tabs is closed or
/// kept as when its last tab closes. Nothing is asked of an agent that is not reached.
private nonisolated func moveCatalogTabs(
    _ ids: [WorkspaceTab.ID],
    to target: Workspace.ID,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    guard let targetWorkspace = state.workspaces[id: target], state.canAskCatalog(of: targetWorkspace) else {
        return []
    }

    let asked = state.askToMoveCatalogTabs(ids, to: target)
    var effects = asked.effects

    for source in asked.sources where state.workspaces[id: source]?.tabs.isEmpty == true && closesWhenEmpty(in: state) {
        effects += closeWorkspace(source, in: &state, onlyIfEmpty: true)
    }

    return effects
}

/// What the person did to one machine, on its header in the sidebar. A machine that
/// is not offered by then, because the list changed, is left alone, but its group is
/// collapsed and expanded all the same.
private nonisolated func apply(
    _ action: MachineHeaderAction,
    toMachineOf section: SidebarSection.ID,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    switch action {
    case .newWorkspace:
        let recent = state.config.newWorkspacesInheritDirectory ? state.recentTab(onMachineOf: section) : nil

        guard section.machine != nil else {
            return addWorkspaceOnThisMac(inDirectoryOf: recent, in: &state)
        }

        // A machine's workspace is its agent's, which says where each of its shells
        // is. The list may have changed since the header or the menu was drawn.
        guard let machine = state.catalogMachine(ofSection: section) else {
            return []
        }

        return state.askForCatalogWorkspace(on: machine, directory: recent?.tab.directory)

    case .reconnect:
        // A Mac's agent that was not reached is tried again, and its tabs with it.
        guard let machine = state.catalogMachine(ofSection: section), machine != .thisMac else {
            return reconnectTabs(onMachineOf: section, in: &state)
        }

        return follow(catalogReduce(catalog: &state.catalog, action: .retry(machine)), in: &state) + reconnectTabs(onMachineOf: section, in: &state)

    case .logIn:
        guard let machine = state.remotes.offered.first(where: { $0.id == section.machine }) else {
            return []
        }

        // The tab is in Zutto's own window.
        if state.frontWindow == .settings {
            state.settings.windowRequest = .close
        }

        // A tab on this Mac, in a workspace of its own, for `ssh` to ask the person
        // in. The line is entered once its shell shows its first prompt: in the
        // catalog's, once its holder listens and the tab is attached.
        guard !state.usesCatalogOnThisMac else {
            return state.askForCatalogWorkspace(on: .thisMac, loggingIn: machine)
        }

        let added = addWorkspace(startingIn: nil, in: &state)

        guard let tab = added.workspace.selectedTab else {
            return added.effects
        }

        return added.effects + [.remotes(.logIn(machine, inTab: tab))]

    case .disable:
        guard let machine = state.remotes.offered.first(where: { $0.id == section.machine }) else {
            return []
        }

        // The settings window may be in front, on any of its panes.
        return state.changeMachines(.change(machine.id, MachineChange(isEnabled: false)), isInSettings: false)

    case .setExpanded(let isExpanded):
        if isExpanded {
            state.collapsedSections.remove(section)
        } else {
            state.collapsedSections.insert(section)
        }

        // The click on the header gave the keyboard to the sidebar, and selected no
        // workspace whose terminal would take it back.
        return focusTerminalInFront(in: state)

    case .newFolderRequested:
        state.askForNewFolderName(in: section, moving: nil)

        return []
    }
}

/// Tries every tab on a machine again, each as "Reconnect Tab" tries one
/// (`reconnect`). Everything on this Mac is left alone, and so is a tab another Zutto
/// took, which only its Take Back takes back.
private nonisolated func reconnectTabs(onMachineOf section: SidebarSection.ID, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    guard let name = section.machine else {
        return []
    }

    var effects: [WorkspacesEffect] = []

    for workspace in state.workspaces where workspace.machine == name {
        // A tab another Zutto took is taken back with its own button only, which
        // its attachment sees to.
        for tab in workspace.tabs {
            effects += changeTabs(ofWorkspace: workspace.id, in: &state) { workspace, _, host in
                reconnect(tab: tab.id, in: &workspace, host: host)
            }
        }
    }

    return effects
}

/// Frees the tabs of a catalog that another Zutto took, whose sessions no window
/// shows any more: that window went, or its Zutto quit. Nobody shows the session,
/// so it is no taking back: the tab goes back to waiting, as one that is not attached,
/// and attaches when it is in front (`attachShownTabsOfCatalog`). While the other
/// window is there nothing is told, and the tab waits for its Take Back; an older
/// holder never tells, and its tab waits so too.
private nonisolated func freeTakenTabs(
    unshown sessions: [String],
    on machine: CatalogMachine?,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    guard let machine, !sessions.isEmpty else {
        return []
    }

    let tabs = state.catalogTabs(on: machine)
    var effects: [WorkspacesEffect] = []

    for session in sessions {
        guard let id = tabs[session] else {
            continue
        }

        effects += changeTabs(ofWorkspace: id.workspace, in: &state) { workspace, _, host in
            free(tab: id, in: &workspace, host: host)
        }
    }

    return effects
}

/// Frees the tabs of a catalog that another Zutto took whose sessions ended: with no
/// holder, nobody shows them. The tab then says why its session ended, as any such tab
/// does, whichever of the end and the holder's word on its window comes first.
private nonisolated func freeTakenTabsOfEndedSessions(on machine: CatalogMachine?, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    guard let machine else {
        return []
    }

    return freeTakenTabs(unshown: state.endedCatalogSessions(on: machine), on: machine, in: &state)
}

/// Moves workspaces and folders to a place of the sidebar: in a group that is a catalog's
/// as its agent is asked (`askToMove`), from wherever in the group they are. In a group
/// that is no catalog's, This Mac's in the old view, which has no folders, its workspaces
/// move among themselves, keeping the places they have among the others in the window.
private nonisolated func moveSidebarItems(
    _ ids: [SidebarRowID],
    to place: SidebarPlace,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    // The group's machine says whose catalog it shows, and not its first workspace.
    if let machine = state.catalogMachine(ofSection: place.section) {
        return state.askToMove(ids, to: place, on: machine)
    }

    guard place.folder == nil else {
        return []
    }

    let places = state.workspaces.indices.filter { state.workspaces[$0].machine == place.section.machine }
    var members = places.map { state.workspaces[$0] }
    let moving = members.map(\.id).filter { ids.contains(.workspace($0)) }
    var target: Workspace.ID?

    if let before = place.before {
        guard case .workspace(let id) = before, let index = members.firstIndex(where: { $0.id == id }) else {
            return []
        }

        // One that moves itself is no row to stand before: the next one that stays is.
        target = members[index...].first { !moving.contains($0.id) }?.id
    }

    members.move(ids: moving, before: target)

    for (place, member) in zip(places, members) {
        state.workspaces[place] = member
    }

    return []
}

/// Gives the keyboard to the terminal of the selected tab in the selected workspace,
/// for example after a rename field went away, or a group of the sidebar was collapsed.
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
        guard state.usesCatalogOnThisMac else {
            return effects + addWorkspace(startingIn: nil, in: &state).effects + mirrorCatalogsAfterLayout(in: &state)
        }

        return effects + mirrorCatalogsAfterLayout(in: &state)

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
    state.collapsedSections = layout.map(Set.init(saved:)) ?? []
    state.savedCatalogViews = layout?.catalogs ?? []

    // With nothing saved yet this is the first launch, which offers to bring over the
    // Claude Code sessions that run elsewhere. With the setting that brings sessions
    // back turned off, Claude Code is never run to ask, and so not for this either.
    // This Mac's workspaces are its agent's: those of the old view the layout kept
    // are set aside, as they are, and kept for a window that uses the old view again.
    // A tab of this Mac's that ran in a session is the catalog's to keep now, and
    // none of the window's (`withoutThisMacsSessions`), whatever store read it.
    // Every machine in the list is its agent's too: a workspace the layout kept of
    // a machine is of a version before that, and goes (`withoutMachinesWorkspaces`).
    let all = layout?.withoutThisMacsSessions().layout.withoutMachinesWorkspaces().workspaces ?? []
    let usesCatalogOnThisMac = state.usesCatalogOnThisMac

    let isSetAside = { (_: SavedWorkspace) in
        usesCatalogOnThisMac
    }

    state.setAside = all.filter(isSetAside)
    state.createdCount = max(state.createdCount, state.setAside.map(\.id).max() ?? 0)

    // Without a word, the person would take them for lost.
    state.showsSetAsideNote = usesCatalogOnThisMac && state.setAside.contains { $0.machine == nil }

    let saved = all.filter { !isSetAside($0) }

    // With this Mac's tabs its catalog's, the first launch offers the import once
    // its agent answers, which lists the sessions.
    state.claudeImportOfferDue = layout == nil && state.usesCatalogOnThisMac && state.config.restoresClaudeSessions

    guard !state.usesCatalogOnThisMac || !saved.isEmpty else {
        // Offered soon after the launch, or not at all.
        let expiry: [WorkspacesEffect] = state.claudeImportOfferDue ? [.claudeImport(.expireOffer(after: WorkspacesState.offerTime))] : []

        return mirrorCatalogsAfterLayout(in: &state) + expiry + state.offerClaudeImportThroughAgent()
    }

    guard let layout else {
        let effects = addWorkspace(startingIn: nil, in: &state).effects + mirrorCatalogsAfterLayout(in: &state)

        guard state.config.restoresClaudeSessions else {
            return effects
        }

        let asked = claudeImportReduce(claudeImport: &state.claudeImport, ownTabs: state.allTabs, action: .firstLaunch)

        return effects + asked.effects.map(WorkspacesEffect.claudeImport)
    }

    guard !saved.isEmpty else {
        return addWorkspace(startingIn: nil, in: &state).effects + mirrorCatalogsAfterLayout(in: &state)
    }

    let workspaces = saved.map {
        Workspace(
            saved: $0,
            withDirectories: state.config.restoresTabDirectories,
            withClaudeSessions: state.config.restoresClaudeSessions
        )
    }

    // A catalog's workspace that was selected is this Mac's first, once the catalog
    // is there.
    let selected = workspaces.first { $0.id == layout.selection } ?? (state.usesCatalogOnThisMac ? nil : workspaces.first)

    state.workspaces = workspaces
    state.selection = selected?.id

    // A counter that is behind an id in use would hand that id out a second time.
    state.createdCount = max(state.createdCount, workspaces.map(\.id).max() ?? 0)

    var effects: [WorkspacesEffect] = []

    for index in state.workspaces.indices {
        effects += connectTabs(of: &state.workspaces[index])
    }

    return effects + mirrorCatalogsAfterLayout(in: &state)
}

/// Connects the tabs of a workspace on this Mac that came back from the last launch,
/// each to the session it ran in, and starts a shell for a tab that has none: a tab
/// that was saved with its session finds it again, and every other tab gets a fresh
/// shell, with the Claude Code session it was saved with brought back once it is
/// known whether that can be resumed. The layout keeps no workspace of a machine.
private nonisolated func connectTabs(of workspace: inout Workspace) -> [WorkspacesEffect] {
    var effects: [WorkspacesEffect] = []

    for tab in workspace.tabs {
        // Whatever ran in the tab runs there still, if the session does: nothing is
        // resumed. A session that is gone is replaced when that is known.
        if let session = tab.relay?.session {
            effects.append(.tabs(.rejoinSession(tab.id, session, on: .thisMac)))

            continue
        }

        effects.append(.tabs(.startSession(tab.id, tab.shellKind)))

        if let session = tab.claudeSession {
            effects.append(.tabs(.checkClaudeSession(tab.id, session)))
        }
    }

    return effects
}

/// What a change to the list of machines means for the workspaces, in the same pass.
///
/// A machine that is gone, as it was: switched off, taken out of the list, or reached
/// elsewhere from now on. Its catalog is no longer shown, its tabs let go of their
/// sessions, which run on there, the window selects a neighbour of a workspace that
/// went, and the connection the tabs shared is ended at once.
///
/// A machine that is back, as it is now: its agent is connected to, and its catalog
/// shown.
///
/// A machine with another destination or kind is both, in that order.
private nonisolated func follow(
    _ changes: (gone: [RemoteMachine], back: [RemoteMachine]),
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    var effects: [WorkspacesEffect] = []

    for machine in changes.gone {
        effects += state.machineGone(machine)
        effects.append(.remotes(.disconnect(machine)))
    }

    // A machine's agent is connected to, and its catalog shown.
    for machine in changes.back {
        effects += state.machineBack(machine)
    }

    return effects + withdrawQuestionAboutWhatIsOutOfSight(in: &state)
}

/// Drops an open question about closing a tab or a workspace that went out of sight
/// with its machine: nobody can see what it asks about.
private nonisolated func withdrawQuestionAboutWhatIsOutOfSight(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    withdrawQuestion(aboutWhatIsGoneFrom: state.shownWorkspaces, closing: &state.closing).map(WorkspacesEffect.closing)
}

/// Appends a workspace on this Mac that the window keeps itself, of the old view, and
/// selects it. It starts with one tab, whose shell starts in `directory`, or in the
/// home directory without one. A catalog's workspace is asked of its agent.
///
/// - Returns: The workspace as it was added, and the effects that start its tab.
private nonisolated func addWorkspace(
    startingIn directory: String?,
    in state: inout WorkspacesState
) -> (workspace: Workspace, effects: [WorkspacesEffect]) {
    state.createdCount += 1

    var workspace = Workspace(id: state.createdCount, number: state.freeWorkspaceNumber)

    let effects = addTab(to: &workspace, directory: directory)

    state.workspaces.append(workspace)
    state.selection = workspace.id

    return (workspace, effects.map(WorkspacesEffect.tabs))
}

/// Adds a workspace on this Mac, its shell in `directory`, or at home without one: one
/// the agent is asked for when this Mac's workspaces are its catalog's, and one the
/// window keeps otherwise.
private nonisolated func addWorkspaceOnThisMac(startingIn directory: String? = nil, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    guard state.usesCatalogOnThisMac else {
        return addWorkspace(startingIn: directory, in: &state).effects
    }

    return state.askForCatalogWorkspace(on: .thisMac, directory: directory)
}

/// Adds a workspace whose shell starts in a directory the person chose from the recent
/// ones or in the panel, on the directory's machine, at its top level, and lists the
/// directory first. On a machine that takes none now none is made, and the directory is
/// listed all the same: one from the panel, whose agent went away meanwhile, can be
/// chosen there a moment later.
///
/// A directory that is gone leaves the list again: a catalog's shell says so by where it
/// starts (`settleAwaitedDirectories`), and for the old view's the directory is looked for.
private nonisolated func addWorkspace(inRecent directory: RecentDirectory, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    let section = SidebarSection.ID(machine: directory.machine)
    var recents = state.recentDirectories.noteChosen(directory)

    guard state.takesAWorkspace(on: section) else {
        return recents.map(WorkspacesEffect.recentDirectories)
    }

    let machine = state.catalogMachine(ofSection: section)
    let effects = if let machine {
        state.askForCatalogWorkspace(on: machine, directory: directory.path)
    } else {
        addWorkspaceOnThisMac(startingIn: directory.path, in: &state)
    }

    if machine == nil {
        recents.append(.lookFor(directory))
    } else if !effects.isEmpty, let tab = state.focusedTab, state.recentDirectories.entries.contains(directory) {
        state.recentDirectories.awaited[tab] = directory
    }

    return effects + recents.map(WorkspacesEffect.recentDirectories)
}

/// Adds a workspace on this Mac whose shell starts in the directory of `recent`, a
/// tab of this Mac's: the agent's for a catalog's tab, looked up first for one of the
/// old view (`checkDirectoryForNewWorkspace`), as for ⌘N. At home without a tab.
private nonisolated func addWorkspaceOnThisMac(
    inDirectoryOf recent: (workspace: Workspace, tab: WorkspaceTab)?,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    guard let recent else {
        return addWorkspaceOnThisMac(in: &state)
    }

    guard state.catalogMachine(of: recent.workspace) == nil else {
        return addWorkspaceOnThisMac(startingIn: recent.tab.directory, in: &state)
    }

    return [.checkDirectoryForNewWorkspace(recent.tab.id)]
}

/// Adds the workspace the person asked for without naming a machine, on the machine
/// of the selected workspace, or on this Mac without a selection. A catalog's is asked
/// of its agent, in the folder the selected workspace is in, its last, and none is made
/// where `canAddWorkspace` says no. With `workspace-inherit-working-directory` on, its
/// shell starts in the directory of the selected tab, as a new tab's does
/// (`TabsAction.newTab`); otherwise, or without a tab, in the home folder there.
private nonisolated func addWorkspaceWhereSelected(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    guard let workspace = state.selectedWorkspace else {
        return addWorkspaceOnThisMac(in: &state)
    }

    let selected = state.config.newWorkspacesInheritDirectory ? workspace.selectedTab : nil

    // A catalog's agent says where each of its shells is, on this Mac or another.
    if let machine = state.catalogMachine(of: workspace) {
        return state.askForCatalogWorkspace(
            on: machine,
            directory: selected.flatMap { workspace.tabs[id: $0]?.directory },
            inFolder: workspace.folder
        )
    }

    // Every machine's workspace is its catalog's.
    guard workspace.machine == nil else {
        return []
    }

    guard let selected else {
        return addWorkspaceOnThisMac(in: &state)
    }

    return [.checkDirectoryForNewWorkspace(selected)]
}

/// Carries a catalog's effects, and does to the workspaces what its reducer handed
/// back: mirrors the catalog that changed, says in the tabs whose holders could not be
/// started that they have none, frees the tabs another Zutto took whose sessions no
/// window shows any more, attaches the tabs whose holders were started at the
/// window's request, asks for a first workspace when the agent turned `ready` with
/// none, has a machine's tabs wait while it is not reached, or is suspected not to be,
/// and attaches them again once it is, or has them go on when it was there all along. A tab whose own wait for its holder is over is not a catalog's action
/// (`attachTabWhoseWaitIsOver`).
private nonisolated func follow(_ changes: CatalogChanges, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    var effects = changes.effects.map(WorkspacesEffect.catalog)

    if let machine = changes.changed {
        effects += mirrorCatalogAfterLayout(of: machine, in: &state)
    }

    // After the mirror, so that a tab it made takes them too.
    if let machine = changes.reported ?? changes.changed {
        state.takeAgentReports(of: machine, quietly: changes.reportedQuietly)
    }

    state.loseCatalogTabs(refused: changes.refused, on: changes.machine)
    effects += freeTakenTabs(unshown: changes.unshown, on: changes.machine, in: &state)
    effects += freeTakenTabsOfEndedSessions(on: changes.changed, in: &state)
    effects += state.yieldTabsShownElsewhere(changes.shownElsewhere, on: changes.machine)
    effects += state.attachCatalogTabs(started: changes.started, on: changes.machine)

    // Only this Mac's: a window always shows this Mac's group.
    if changes.turnedReady == .thisMac {
        effects += [.catalog(.send(.thisMac, MachineCatalog.settings(of: state.config, colors: state.windowColors)))]
        effects += state.askForFirstCatalogWorkspace(on: .thisMac)
        effects += state.offerClaudeImportThroughAgent()
    } else if let machine = changes.turnedReady {
        effects += state.tellSettings(toMachine: machine)
    }

    // Only this Mac's agent is asked for the sessions to import.
    if let answer = changes.claudeSessions, changes.machine == .thisMac {
        effects += state.takeClaudeSessions(answer)
    }

    // A machine that is not reached has its tabs wait, and attach again once it is.
    if let machine = changes.notReached {
        effects += state.waitForMachine(machine)
    }

    if let machine = changes.suspected {
        effects += state.waitForSuspectedMachine(machine)
    }

    if let machine = changes.reached {
        effects += state.attachReconnectingTabs(on: machine)
    }

    // One that was only suspected has them go on.
    if let machine = changes.wasThere {
        effects += state.goOnWithTabs(on: machine)
    }

    return effects
}

/// Mirrors every catalog the window knows into it, once the layout of the last launch
/// was brought back: this Mac's first.
private nonisolated func mirrorCatalogsAfterLayout(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    let machines = state.catalog.machines.keys.sorted { ($0.remoteName ?? "") < ($1.remoteName ?? "") }

    return machines.flatMap { mirrorCatalogAfterLayout(of: $0, in: &state) }
}

/// Mirrors a machine's catalog into the window, once the layout of the last launch was
/// brought back, and, for this Mac's, asks for a first workspace when one is due; a
/// window with none selected selects the first in sight once this Mac's catalog is
/// known. A question about closing what the mirror took away goes with it.
private nonisolated func mirrorCatalogAfterLayout(of machine: CatalogMachine, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    guard state.catalog.machines[machine] != nil, state.layoutPhase != .idle else {
        return []
    }

    var effects = state.mirrorCatalog(of: machine)

    if machine == .thisMac {
        effects += state.askForFirstCatalogWorkspace(on: .thisMac)
    }

    // Once this Mac's catalog is known, so that this Mac's come first.
    if state.selection == nil, state.catalog.machines[.thisMac]?.view != nil || !state.usesCatalogOnThisMac {
        state.selection = state.shownWorkspaces.first?.id
    }

    return effects + withdrawQuestionAboutWhatIsGone(in: &state)
}

/// Opens a tab on this Mac whose shell starts in `directory`, and enters `line` in it
/// once its shell shows its first prompt: in the selected workspace when that is on
/// this Mac, otherwise in a new workspace on this Mac, as an import makes one. A tab of
/// this Mac's catalog has the line entered once its holder listens and it is attached
/// (`MachineCatalog.lines`); while that catalog takes nothing, as before its agent
/// answered, the window says that the tab could not be opened, never nothing.
private nonisolated func openTabOnThisMac(
    in directory: String,
    entering line: String,
    in state: inout WorkspacesState
) -> [WorkspacesEffect] {
    if let workspace = state.selectedWorkspace, state.host(of: workspace) == .thisMac {
        if state.catalogMachine(of: workspace) == .thisMac {
            return sayWhenNotOpened(state.askForCatalogTab(in: workspace.id, directory: directory, entering: line), in: &state)
        }

        if workspace.catalog == nil {
            var effects = changeTabs(ofWorkspace: workspace.id, in: &state) { workspace, config, host in
                tabsReduce(workspace: &workspace, config: config, host: host, action: .newTabDirectoryChecked(directory)).effects
            }

            // The new tab, which a new tab is selected as.
            if let tab = state.workspaces[id: workspace.id]?.selectedTab, tab != workspace.selectedTab {
                effects.append(.tabs(.enterCommand(tab, line)))
            }

            return effects
        }
    }

    guard state.usesCatalogOnThisMac else {
        let added = addWorkspace(startingIn: directory, in: &state)

        guard let tab = added.workspace.selectedTab else {
            return added.effects
        }

        return added.effects + [.tabs(.enterCommand(tab, line))]
    }

    return sayWhenNotOpened(state.askForCatalogWorkspace(on: .thisMac, directory: directory, entering: line), in: &state)
}

/// The effects of asking this Mac's catalog for the tab, which are none when it took
/// nothing: the window then says so.
private nonisolated func sayWhenNotOpened(_ effects: [WorkspacesEffect], in state: inout WorkspacesState) -> [WorkspacesEffect] {
    if effects.isEmpty {
        state.claudeSkill = .tabNotOpened
    }

    return effects
}

/// Gives each Claude Code session that is imported a workspace of its own, after the
/// existing ones, and selects the first of them. The workspace's one tab starts in the
/// session's folder and enters the command that resumes the session, or starts Claude
/// Code anew when the session holds no conversation yet. A session whose id is not one
/// Claude Code would give is skipped.
///
/// The sessions keep running where they are: Zutto ends nothing.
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
/// and it is not the only workspace in sight, which stays so that the window does.
private nonisolated func closesWhenEmpty(in state: WorkspacesState) -> Bool {
    state.config.closesWorkspaceWithLastTab && state.shownWorkspaces.count > 1
}

/// Changes the tabs of one workspace, and sees to what the change means for the window.
/// A workspace that is gone is left alone.
///
/// This is the one place a workspace follows its last tab out, so that every way a tab
/// goes away comes through it: closed by the person, left by its shell, or moved to
/// another workspace. And a tab that went away while a question about closing it is
/// open takes the question along.
///
/// - Parameter change: Changes the workspace, with the settings to read and where
///   the workspace's tabs run, and returns the tabs' effects.
private nonisolated func changeTabs(
    ofWorkspace id: Workspace.ID,
    in state: inout WorkspacesState,
    _ change: (inout Workspace, Config, WorkspaceHost) -> [TabsEffect]
) -> [WorkspacesEffect] {
    guard let index = state.workspaces.firstIndex(id: id) else {
        return []
    }

    let before = state.workspaces[index]
    let hadTabs = !before.tabs.isEmpty

    // Nothing is done for a workspace whose machine is not in use, which none is.
    guard let host = state.host(of: before) else {
        return []
    }

    var effects = change(&state.workspaces[index], state.config, host).map(WorkspacesEffect.tabs)

    effects += state.askToCloseCatalogTabs(goneFrom: before)

    // The mirror may have put the workspaces in another order.
    if hadTabs, state.workspaces[id: id]?.tabs.isEmpty == true, closesWhenEmpty(in: state) {
        effects += closeWorkspace(id, in: &state)
    }

    return effects + withdrawQuestionAboutWhatIsGone(in: &state)
}

/// Closes the target without asking: nothing runs in it, or the person said to close
/// it anyway. No action does this, so that nothing closes without the question.
/// Quitting closes nothing here: the app quits itself.
private nonisolated func close(_ target: CloseTarget, in state: inout WorkspacesState) -> [WorkspacesEffect] {
    // A catalog's tab or workspace closes only through an agent that answers: the
    // note says that it does not.
    if let workspace = workspace(closedBy: target).flatMap({ state.workspaces[id: $0] }), !state.canAskCatalog(of: workspace) {
        return []
    }

    switch target {
    case .tab(let tab):
        return changeTabs(ofWorkspace: tab.workspace, in: &state) { workspace, _, _ in
            closeTabs([tab], keeping: nil, in: &workspace)
        }

    case .tabs(let tabs, let kept):
        guard let workspace = tabs.first?.workspace ?? kept?.workspace else {
            return []
        }

        return changeTabs(ofWorkspace: workspace, in: &state) { workspace, _, _ in
            closeTabs(tabs, keeping: kept, in: &workspace)
        }

    case .workspace(let id):
        return closeWorkspace(id, in: &state)

    // Every session of this Mac is its agent's to end (`WorkspacesState+EndingEverything`),
    // and to start again (`WorkspacesState+CatalogRenewing`).
    case .app, .everything, .renewal:
        return []
    }
}

/// The workspace a close takes from, or `nil` for quitting.
private nonisolated func workspace(closedBy target: CloseTarget) -> Workspace.ID? {
    switch target {
    case .tab(let tab): tab.workspace
    case .tabs(let tabs, let kept): tabs.first?.workspace ?? kept?.workspace
    case .workspace(let id): id
    case .app, .everything, .renewal: nil
    }
}

/// Takes a workspace out of the window and ends the shells of its tabs. The selection
/// moves on if it was on that workspace: back to the one selected before it, or else to
/// the one that takes its place in the sidebar, among those in sight.
///
/// The sessions of a catalog's workspace are its agent's, which is asked to close it.
///
/// - Parameter onlyIfEmpty: Whether a catalog's workspace is closed only if the agent
///   finds it empty: the window closes it because its last tab was moved away.
private nonisolated func closeWorkspace(_ id: Workspace.ID, in state: inout WorkspacesState, onlyIfEmpty: Bool = false) -> [WorkspacesEffect] {
    guard let closed = state.workspaces[id: id] else {
        return []
    }

    var inSight = state.shownWorkspaces

    state.selection = inSight.remove(id: id, selection: state.selection, recent: state.recentWorkspaces.ids)
    state.workspaces.removeAll { $0.id == id }

    // The agent ends a catalog's sessions, when it is asked to close the workspace.
    guard closed.catalog != nil else {
        let ended = closed.tabs.flatMap { endSession(of: $0) }.map(WorkspacesEffect.tabs)

        return ended + withdrawQuestionAboutWhatIsGone(in: &state)
    }

    let letGo = closed.tabs.map { WorkspacesEffect.tabs(.letGoOfSession($0.id)) }

    return letGo + state.askToCloseCatalogWorkspace(closed, onlyIfEmpty: onlyIfEmpty) + withdrawQuestionAboutWhatIsGone(in: &state)
}

/// Drops an open question about closing what is no longer in the window.
private nonisolated func withdrawQuestionAboutWhatIsGone(in state: inout WorkspacesState) -> [WorkspacesEffect] {
    withdrawQuestion(aboutWhatIsGoneFrom: state.workspaces, closing: &state.closing).map(WorkspacesEffect.closing)
}

/// The effects that end, by its process, every session of the window that nobody
/// would find again once the app is gone: those of this Mac's tabs outside its
/// catalog, of which a tab of the old view has none.
private nonisolated func endSessionsNobodyWouldFindAgain(in state: WorkspacesState) -> [WorkspacesEffect] {
    state.workspaces.flatMap { workspace -> [WorkspacesEffect] in
        // A catalog's sessions are the agent's, which keeps them.
        guard workspace.catalog == nil else {
            return []
        }

        return workspace.tabs.compactMap { tab in
            guard let session = tab.relay?.sessionNobodyWouldFindAgain else {
                return nil
            }

            return .tabs(.endSessionNow(tab.id, session))
        }
    }
}
