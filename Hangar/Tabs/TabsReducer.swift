//
//  TabsReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to the tabs of one workspace and returns the side effects it calls for.
/// This is the only place the tabs change.
///
/// - Parameter config: The settings, which the reducer reads and never changes.
/// - Returns: The effects, and the tabs the person asked to close, when the action was
///   such a request. Those are for the window to close: it asks first when something
///   still runs in them.
@discardableResult
nonisolated func tabsReduce(
    workspace: inout Workspace,
    config: Config,
    action: TabsAction
) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?) {
    var closeRequest: TabsCloseRequest?

    let effects = reduce(workspace: &workspace, config: config, action: action, closeRequest: &closeRequest)

    return (effects, closeRequest)
}

private nonisolated func reduce(
    workspace: inout Workspace,
    config: Config,
    action: TabsAction,
    closeRequest: inout TabsCloseRequest?
) -> [TabsEffect] {
    switch action {
    case .newTab:
        // With inheriting off, or without a tab to inherit from, a new tab starts at home.
        guard config.newTabsInheritDirectory, let selected = workspace.selectedTab else {
            return addTab(to: &workspace, directory: nil, behindRelay: config.usesRelay)
        }

        return [.checkDirectoryForNewTab(selected)]

    case .newTabDirectoryChecked(let directory):
        return addTab(to: &workspace, directory: directory, behindRelay: config.usesRelay)

    case .tab(let id, let action):
        return apply(action, toTab: id, in: &workspace, closeRequest: &closeRequest)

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

    case .focusTerminal:
        return focusSelectedTerminal(in: workspace)

    case .search(let action, let id):
        return search(action, inTab: id, of: &workspace)

    case .clearScreen:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.clearScreen(tab)]
    }
}

/// What the person did to one tab, in the tab strip or with a command. A request to
/// close is not carried out here: it is set in `closeRequest`, for the window. A tab
/// that is gone by then is left alone, and with no tab to close, nothing is requested.
/// A request for a fresh terminal view, or for none, changes nothing in the tab but its
/// find bar, which closes: the tab follows what its terminal reports.
private nonisolated func apply(
    _ action: TabAction,
    toTab id: WorkspaceTab.ID,
    in workspace: inout Workspace,
    closeRequest: inout TabsCloseRequest?
) -> [TabsEffect] {
    switch action {
    case .select:
        workspace.selectedTab = id

        return []

    case .rename(let name):
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        workspace.tabs[id: id]?.name = name.isEmpty ? nil : name

        return []

    case .renameEnded:
        return focusSelectedTerminal(in: workspace)

    case .closeRequested:
        if workspace.tabs[id: id] != nil {
            closeRequest = .tab(id)
        }

        return []

    case .closeOthersRequested:
        closeRequest = request(closing: workspace.tabs.ids(otherThan: id), keeping: id)

        return []

    case .closeToTheRightRequested:
        closeRequest = request(closing: workspace.tabs.ids(after: id), keeping: id)

        return []

    case .reattach:
        // A tab on the relay whose session is there, with a view or without one.
        guard let index = workspace.tabs.firstIndex(id: id), workspace.tabs[index].relay?.phase.isConnected == true else {
            return []
        }

        return endSearch(ofTabAt: index, in: &workspace) + [.attachTerminal(id)]

    case .detach:
        guard let index = workspace.tabs.firstIndex(id: id), workspace.tabs[index].relay?.phase == .attached else {
            return []
        }

        return endSearch(ofTabAt: index, in: &workspace) + [.detachTerminal(id)]
    }
}

/// Closes the find bar of a tab whose terminal view goes away, if it is open: what
/// SwiftTerm found lives in that view. The keyboard is not given to the terminal, as it
/// is when the person closes the bar: the view is on its way out, and the next one
/// takes the keyboard when it lands in the window.
private nonisolated func endSearch(ofTabAt index: Int, in workspace: inout Workspace) -> [TabsEffect] {
    let id = workspace.tabs[index].id

    return searchReduce(search: &workspace.tabs[index].search, action: .end).map { TabsEffect.search($0, in: id) }
}

/// The request to close several tabs around the one that is kept, or none when there is
/// no tab to close.
private nonisolated func request(closing tabs: [WorkspaceTab.ID], keeping kept: WorkspaceTab.ID) -> TabsCloseRequest? {
    tabs.isEmpty ? nil : .tabs(tabs, keeping: kept)
}

/// Gives the keyboard to the terminal of the selected tab.
private nonisolated func focusSelectedTerminal(in workspace: Workspace) -> [TabsEffect] {
    guard let tab = workspace.selectedTab else {
        return []
    }

    return [.focusTerminal(tab)]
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

    // SwiftTerm searches in the terminal view, and a detached tab has none.
    guard wasOpen || workspace.tabs[index].relay?.phase.hasView != false else {
        return []
    }

    var effects = searchReduce(search: &workspace.tabs[index].search, action: action)
        .map { TabsEffect.search($0, in: id) }

    if wasOpen, workspace.tabs[index].search == nil {
        effects.append(.focusTerminal(id))
    }

    return effects
}

/// Appends a tab, selects it and asks for its shell. The shell starts in `directory`,
/// or in the home directory without one.
///
/// No action does only this, so it is not private: the workspaces reducer gives a new
/// workspace its first tab with it.
///
/// - Parameter behindRelay: Whether the settings put a new tab's shell behind the relay.
///   The effect that starts the tab's session says which way its shell runs, as the tab
///   has it here.
nonisolated func addTab(to workspace: inout Workspace, directory: String?, behindRelay: Bool) -> [TabsEffect] {
    workspace.createdTabCount += 1

    let tab = WorkspaceTab(
        id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount),
        directory: directory,
        relay: behindRelay ? TabRelay() : nil
    )

    workspace.tabs.append(tab)
    workspace.selectedTab = tab.id

    return [.startSession(tab.id, tab.shellKind)]
}

/// Closes tabs without asking, and asks for their shells to end. The selection moves on
/// if it was on one of them, or to `kept`, the tab they were closed around, when one is
/// given and still there.
///
/// No action does this, so that no view can close a tab without the question being
/// asked: the workspaces reducer calls it once nothing runs in the tabs, or the person
/// said to close them anyway.
nonisolated func closeTabs(
    _ ids: [WorkspaceTab.ID],
    keeping kept: WorkspaceTab.ID?,
    in workspace: inout Workspace
) -> [TabsEffect] {
    let effects = ids.flatMap { closeTab($0, in: &workspace) }

    if let kept, workspace.tabs[id: kept] != nil {
        workspace.selectedTab = kept
    }

    return effects
}

/// Takes tabs out of a workspace, for another one: their shells keep running. A find bar
/// that is open in one of them closes. The selection moves on if it was on one of them,
/// as when a tab closes. A tab that is not in the workspace is not taken.
///
/// No action does only this, so it is not private: the workspaces reducer moves tabs
/// with it and `receiveTabs`.
///
/// - Returns: The tabs that were taken, in the order of the strip, and the effects that
///   close their find bars.
nonisolated func takeTabs(
    _ ids: Set<WorkspaceTab.ID>,
    from workspace: inout Workspace
) -> (tabs: [WorkspaceTab], effects: [TabsEffect]) {
    var taken: [WorkspaceTab] = []
    var effects: [TabsEffect] = []

    for var tab in workspace.tabs where ids.contains(tab.id) {
        let searchEffects = searchReduce(search: &tab.search, action: .end)

        effects += searchEffects.map { TabsEffect.search($0, in: tab.id) }

        workspace.selectedTab = workspace.tabs.remove(id: tab.id, selection: workspace.selectedTab)
        taken.append(tab)
    }

    return (taken, effects)
}

/// Appends tabs that were taken from another workspace, each under the next number of
/// this one, and moves their sessions along: their shells keep running. A tab running
/// Claude Code is asked for its session again, under its new id, while the settings
/// keep sessions. A workspace without a selected tab selects the first tab that comes in;
/// otherwise its selection stays. A tab on the relay stays on it, attached or not.
nonisolated func receiveTabs(_ tabs: [WorkspaceTab], in workspace: inout Workspace, config: Config) -> [TabsEffect] {
    var effects: [TabsEffect] = []
    var first: WorkspaceTab.ID?

    for tab in tabs {
        workspace.createdTabCount += 1

        let moved = tab.moved(to: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount))

        workspace.tabs.append(moved)
        effects.append(.moveSession(tab.id, to: moved.id))
        first = first ?? moved.id

        if config.restoresClaudeSessions, moved.isRunningClaudeCode {
            effects.append(.findClaudeSession(moved.id, known: moved.claudeSession))
        }
    }

    if workspace.selectedTab == nil {
        workspace.selectedTab = first
    }

    return effects
}

/// Removes a tab and asks for its shell to end. The selection moves on if it was on that tab.
private nonisolated func closeTab(_ id: WorkspaceTab.ID, in workspace: inout Workspace) -> [TabsEffect] {
    guard let tab = workspace.tabs[id: id] else {
        return []
    }

    workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab)

    return endSession(of: tab)
}

/// The effects that end what a tab that is closed runs. Its shell is ended through
/// the tab's terminal, which for a tab on the relay tells its session. A session the
/// tab cannot speak to hears nothing of that, and is ended by its process as well.
///
/// No action does only this, so it is not private: the workspaces reducer ends the
/// tabs of a workspace that closes with it.
nonisolated func endSession(of tab: WorkspaceTab) -> [TabsEffect] {
    guard let session = tab.relay?.sessionOnlyItsProcessCanEnd else {
        return [.endSession(tab.id)]
    }

    return [.endSession(tab.id), .endSessionNow(tab.id, session)]
}

/// A shell that ends sooner than this after it started did not end because the person
/// was done with it: something is wrong with the shell or its startup files.
private nonisolated let earlyExit = Duration.seconds(1)

/// What a report from a tab's terminal means for the tab. A new title or program status
/// is recorded, and an empty title clears the one before it. A command that was entered
/// brings the directory the shell is in now. A program that gets blocked, finishes or
/// fails makes the tab ask for attention, and one that goes on stops it asking. A shell
/// that ended closes its tab, unless it ended right after it started: that tab stays
/// open with a message, or a broken shell would make tabs vanish without a word. A tab
/// on the relay records the session that was started for it, that its terminal has a
/// fresh view, or none, and that its session is gone: the state follows what the
/// session reports, and not what the person asked for. A tab that comes back from the
/// last launch takes what its session kept when it is painted, and gets a new session
/// when the one it had is gone. A tab that is not on the relay records none of these.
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
        setTitle(title, ofTabAt: index, in: &workspace)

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

    case .sessionStarted(let session):
        // Kept between launches, so that the tab finds its session again.
        workspace.tabs[index].relay?.session = session

        return []

    case .attached(let title, let status):
        guard let relay = workspace.tabs[index].relay else {
            return []
        }

        // The count is what tells the window to read the tab's terminal again: the
        // session has the fresh view by now. The view takes the keyboard itself when
        // it lands in the window, so nothing is asked for here.
        workspace.tabs[index].relay?.viewCount += 1

        // A find bar that was opened since the person asked searched the view that
        // is gone now.
        let effects = endSearch(ofTabAt: index, in: &workspace)

        switch relay.phase {
        case .attached, .detached:
            workspace.tabs[index].relay?.phase = .attached

            return effects

        // A tab whose session is gone got a view to say so in, and stays lost.
        case .lost:
            return effects

        case .rejoining:
            workspace.tabs[index].relay?.phase = .attached

            return effects + takeWhatTheSessionKept(title: title, status: status, forTabAt: index, in: &workspace, config: config)
        }

    case .detached:
        guard workspace.tabs[index].relay?.phase == .attached else {
            return []
        }

        workspace.tabs[index].relay?.phase = .detached

        return endSearch(ofTabAt: index, in: &workspace)

    case .sessionLost(let loss):
        if workspace.tabs[index].relay?.phase == .rejoining, loss == .unreachable || loss == .sessionEnded {
            return replaceSessionThatIsGone(ofTabAt: index, in: &workspace, config: config)
        }

        return loseSession(ofTabAt: index, in: &workspace, to: loss)
    }
}

/// Records the title a program gave a tab's terminal. A program clears the title it set
/// by sending an empty one, as Claude Code does when it exits. The tab then shows its
/// fallback again instead of nothing.
private nonisolated func setTitle(_ title: String, ofTabAt index: Int, in workspace: inout Workspace) {
    let isBlank = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

    workspace.tabs[index].title = isBlank ? nil : title
}

/// A tab found its session again after a launch, and was painted: it takes the title
/// and the status of its program as the session kept them, which a tab that was open
/// all along was told as they changed.
///
/// What the program did while the app was closed is news the person has not seen: a
/// program that finished, failed or got blocked meanwhile marks the tab as if the app
/// had been open. The window does not make a sound for it: see `workspacesReduce`.
/// What the person had seen before the app was quit is no news: a program that is
/// still where they saw it, finished or failed, does not mark the tab again at every
/// launch.
///
/// The Claude Code session the tab was saved with is followed as after any report:
/// with Claude Code still there it is asked for again, and otherwise it is forgotten.
/// It is never resumed: whatever ran in the tab runs there still, or was left by the
/// person.
private nonisolated func takeWhatTheSessionKept(
    title: String?,
    status: ProgramStatus?,
    forTabAt index: Int,
    in workspace: inout Workspace,
    config: Config
) -> [TabsEffect] {
    let seenBefore = workspace.tabs[index].relay?.outcomeSeenBefore

    workspace.tabs[index].relay?.outcomeSeenBefore = nil

    setTitle(title ?? "", ofTabAt: index, in: &workspace)
    record(status, onTabAt: index, in: &workspace, isNewActivity: true)

    if let seenBefore, status?.activity == seenBefore {
        workspace.tabs[index].outcomeWasSeen = true
    }

    return followClaudeSession(ofTabAt: index, in: &workspace, config: config, isNewActivity: true)
}

/// A tab came back from the last launch, and the session it ran in is gone: its shell
/// ended while the app was closed, the Mac restarted, or macOS ended what the app had
/// left running. The tab gets what a tab without a session gets at launch: a fresh
/// shell, which runs as the settings say now, where its last one was, and the Claude
/// Code session it was saved with is brought back there, once it is known whether it
/// can be resumed.
private nonisolated func replaceSessionThatIsGone(
    ofTabAt index: Int,
    in workspace: inout Workspace,
    config: Config
) -> [TabsEffect] {
    let id = workspace.tabs[index].id

    workspace.tabs[index].relay = config.usesRelay ? TabRelay() : nil
    workspace.tabs[index].title = nil
    workspace.tabs[index].status = nil
    workspace.tabs[index].outcomeWasSeen = false

    let tab = workspace.tabs[index]
    var effects: [TabsEffect] = [.endSession(id), .startSession(id, tab.shellKind)]

    if let session = tab.claudeSession {
        effects.append(.checkClaudeSession(id, session))
    }

    return effects
}

/// A tab's session is gone, for this reason, and no new one takes its place: it went
/// while the app runs, could not be started, or is there and cannot be spoken to. The
/// tab stays, and says so. Its find bar
/// closes, because nothing more comes to find. A tab that has no terminal view asks
/// for one, to say in what happened: no session is there to paint it, and its shell
/// hands it over as it is.
private nonisolated func loseSession(
    ofTabAt index: Int,
    in workspace: inout Workspace,
    to loss: SessionLoss
) -> [TabsEffect] {
    guard let relay = workspace.tabs[index].relay else {
        return []
    }

    let id = workspace.tabs[index].id

    workspace.tabs[index].relay?.phase = .lost(loss)

    let effects = endSearch(ofTabAt: index, in: &workspace)

    return relay.phase.hasView ? effects : effects + [.attachTerminal(id)]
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
