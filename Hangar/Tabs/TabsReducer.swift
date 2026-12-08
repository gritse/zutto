//
//  TabsReducer.swift
//  Hangar
//

import Foundation

/// Applies an action to the tabs of one workspace and returns the side effects it calls for.
/// This is the only place the tabs change.
///
/// A workspace on another machine has tabs that are sessions there, and what this Mac
/// knows of a tab's shell is not asked for them, because it is not about them (#60,
/// #18, #20): a new tab is added at once, in the home folder there, no directory is
/// recorded, and no Claude Code session is looked up, kept or brought back. A workspace
/// whose machine cannot be worked on gets no new tab and no session.
///
/// - Parameters:
///   - config: The settings, which the reducer reads and never changes.
///   - host: Where the workspace's tabs run, as the window knows it now.
/// A workspace of a catalog (`Workspace.catalog`) has tabs that are the catalog's
/// sessions: a new tab, a name and a new order are the window's to ask of the agent,
/// and handed back, the tabs as they were; a tab that closes lets go of its session,
/// which the agent ends when the window asks it to close it; and a tab whose holder
/// does not listen yet attaches again a moment later, a few times, and is never
/// given a session of another kind.
///
/// - Returns: The effects; the tabs the person asked to close, when the action was
///   such a request, which are for the window to close: it asks first when something
///   still runs in them; and what was asked of a catalog's tabs, for the window to
///   ask the agent for.
@discardableResult
nonisolated func tabsReduce(
    workspace: inout Workspace,
    config: Config,
    host: WorkspaceHost,
    action: TabsAction
) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?, catalogChange: CatalogTabChange?) {
    var closeRequest: TabsCloseRequest?
    var catalogChange: CatalogTabChange?

    let effects = reduce(
        workspace: &workspace,
        config: config,
        host: host,
        action: action,
        closeRequest: &closeRequest,
        catalogChange: &catalogChange
    )

    return (effects, closeRequest, catalogChange)
}

private nonisolated func reduce(
    workspace: inout Workspace,
    config: Config,
    host: WorkspaceHost,
    action: TabsAction,
    closeRequest: inout TabsCloseRequest?,
    catalogChange: inout CatalogTabChange?
) -> [TabsEffect] {
    switch action {
    case .newTab:
        // Nothing can be started on a machine that cannot be worked on.
        guard host.isAvailable else {
            return []
        }

        // With inheriting off, or without a tab to inherit from, a new tab starts at
        // home. So does every tab on another machine that is no catalog's: where
        // the selected tab's shell is there, this Mac cannot tell.
        guard knowsDirectories(of: workspace, host), config.newTabsInheritDirectory, let selected = workspace.selectedTab else {
            return addTab(to: &workspace, directory: nil, host: host, catalogTab: &catalogChange)
        }

        // A catalog's agent says where each of its shells is.
        if workspace.catalog != nil {
            return addTab(to: &workspace, directory: workspace.tabs[id: selected]?.directory, host: host, catalogTab: &catalogChange)
        }

        return [.checkDirectoryForNewTab(selected)]

    case .newTabDirectoryChecked(let directory):
        guard host.isAvailable else {
            return []
        }

        return addTab(to: &workspace, directory: directory, host: host, catalogTab: &catalogChange)

    case .tab(let id, let action):
        return apply(action, toTab: id, in: &workspace, host: host, closeRequest: &closeRequest, catalogChange: &catalogChange)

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
        // The order of a catalog's tabs is the agent's, which the window asks.
        guard workspace.catalog == nil else {
            catalogChange = .move(ids, before: target)

            return []
        }

        workspace.tabs.move(ids: ids, before: target)

        return []

    case .terminal(let id, let event):
        return apply(event, toTab: id, in: &workspace, config: config, host: host)

    case .claudeSessionFound(let id, let session):
        // The answer can come after Claude Code is gone from the tab, or after the
        // setting that keeps sessions was turned off. A tab on another machine is
        // never given one: whatever was found runs on this Mac, and is not the tab's.
        guard tracksClaude(in: workspace, host), config.restoresClaudeSessions, workspace.tabs[id: id]?.isRunningClaudeCode == true else {
            return []
        }

        workspace.tabs[id: id]?.claudeSession = session

        return []

    case .claudeSessionChecked(let id, let canResume):
        // Nothing is ever brought back in a tab on another machine.
        guard tracksClaude(in: workspace, host), config.restoresClaudeSessions, let tab = workspace.tabs[id: id] else {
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
    host: WorkspaceHost,
    closeRequest: inout TabsCloseRequest?,
    catalogChange: inout CatalogTabChange?
) -> [TabsEffect] {
    switch action {
    case .reconnect:
        return reconnect(tab: id, in: &workspace, host: host)

    case .select:
        workspace.selectedTab = id

        return []

    case .rename(let name):
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let named = name.isEmpty ? nil : name

        // A catalog's tab is named by the agent, which the window asks.
        guard workspace.catalog == nil else {
            if workspace.tabs[id: id] != nil {
                catalogChange = .rename(id, to: named)
            }

            return []
        }

        workspace.tabs[id: id]?.name = named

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

/// A new tab where the person asked for one: appended here, or, in a workspace of a
/// catalog, handed to the window to ask the agent for.
private nonisolated func addTab(
    to workspace: inout Workspace,
    directory: String?,
    host: WorkspaceHost,
    catalogTab: inout CatalogTabChange?
) -> [TabsEffect] {
    guard workspace.catalog == nil else {
        catalogTab = .newTab(directory: directory)

        return []
    }

    return addTab(to: &workspace, directory: directory, on: host)
}

/// Appends a tab, selects it and asks for its shell. The shell starts in `directory`,
/// or in the home directory without one.
///
/// No action does only this, so it is not private: the workspaces reducer gives a new
/// workspace its first tab with it.
///
/// A tab on another machine is always behind the relay: there is nothing else for it
/// to run in. One on this Mac never is: this Mac's sessions are its catalog's, whose
/// tabs the window does not add itself. It starts in the home folder there, and is
/// given no directory. Nothing is added to a workspace whose machine cannot be worked on.
///
/// - Parameter host: Where the workspace's tabs run.
nonisolated func addTab(
    to workspace: inout Workspace,
    directory: String?,
    on host: WorkspaceHost
) -> [TabsEffect] {
    guard let place = host.place else {
        return []
    }

    workspace.createdTabCount += 1

    let tab = WorkspaceTab(
        id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount),
        directory: host.knowsTabDirectories ? directory : nil,
        relay: host.tabsAreAlwaysSessions ? TabRelay() : nil
    )

    workspace.tabs.append(tab)
    workspace.selectedTab = tab.id

    return [.startSession(tab.id, tab.shellKind, on: place)]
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
    in workspace: inout Workspace,
    on host: WorkspaceHost
) -> [TabsEffect] {
    let effects = ids.flatMap { closeTab($0, in: &workspace, host: host) }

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
/// keep sessions, and not on another machine, where none is looked up. A workspace
/// without a selected tab selects the first tab that comes in; otherwise its selection
/// stays. A tab on the relay stays on it, attached or not.
nonisolated func receiveTabs(
    _ tabs: [WorkspaceTab],
    in workspace: inout Workspace,
    config: Config,
    host: WorkspaceHost
) -> [TabsEffect] {
    var effects: [TabsEffect] = []
    var first: WorkspaceTab.ID?

    for tab in tabs {
        workspace.createdTabCount += 1

        let moved = tab.moved(to: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount))

        workspace.tabs.append(moved)
        effects.append(.moveSession(tab.id, to: moved.id))
        first = first ?? moved.id

        if tracksClaude(in: workspace, host), config.restoresClaudeSessions, moved.isRunningClaudeCode {
            effects.append(.findClaudeSession(moved.id, known: moved.claudeSession))
        }
    }

    if workspace.selectedTab == nil {
        workspace.selectedTab = first
    }

    return effects
}

/// Removes a tab and asks for its shell to end. The selection moves on if it was on that tab.
private nonisolated func closeTab(_ id: WorkspaceTab.ID, in workspace: inout Workspace, host: WorkspaceHost) -> [TabsEffect] {
    guard let tab = workspace.tabs[id: id] else {
        return []
    }

    workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab)

    // The agent ends a catalog's session, when the window asks it to close it.
    guard workspace.catalog == nil else {
        return [.letGoOfSession(id)]
    }

    return endSession(of: tab, on: host)
}

/// The effects that end what a tab that is closed runs. Its shell is ended through
/// the tab's terminal, which for a tab on the relay tells its session. A session the
/// tab cannot speak to hears nothing of that, and is ended by its process as well.
///
/// On another machine a tab cannot say it either while it is still finding its
/// session: its connection may not be there yet. Such a session is ended by asking
/// its machine, which is a try and no more: a machine that is not reached keeps the
/// session (#19). A machine that cannot be worked on is not asked at all, and its
/// sessions stay.
///
/// No action does only this, so it is not private: the workspaces reducer ends the
/// tabs of a workspace that closes with it.
nonisolated func endSession(of tab: WorkspaceTab, on host: WorkspaceHost) -> [TabsEffect] {
    guard host.isRemote else {
        guard let session = tab.relay?.sessionOnlyItsProcessCanEnd else {
            return [.endSession(tab.id)]
        }

        return [.endSession(tab.id), .endSessionNow(tab.id, session, on: .thisMac)]
    }

    guard let machine = host.machine, let session = tab.relay?.sessionOnlyItsMachineCanEnd else {
        return [.endSession(tab.id)]
    }

    return [.endSession(tab.id), .endSessionNow(tab.id, session, on: .machine(machine))]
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
    config: Config,
    host: WorkspaceHost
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
        // A tab on another machine has none: a path here says nothing about there.
        if let directory, host.knowsTabDirectories, workspace.catalog == nil {
            workspace.tabs[index].directory = directory
        }

        // With no program reporting, the command was entered at the shell: a session
        // that was brought back, or could not be, is not what the tab is for any more.
        if workspace.tabs[index].status == nil {
            workspace.tabs[index].claudeSession = nil
        }

        return []

    // A catalog's tab has its status from its agent alone (`takeAgentReports`).
    case .programStatusChanged where workspace.catalog != nil:
        return []

    case .programStatusChanged(let status):
        let isNewActivity = status?.activity != workspace.tabs[index].status?.activity

        record(status, onTabAt: index, in: &workspace, isNewActivity: isNewActivity)

        return followClaudeSession(ofTabAt: index, in: &workspace, config: config, host: host, isNewActivity: isNewActivity)

    case .exited(let code, let ranFor):
        guard let ranFor, ranFor < earlyExit else {
            return closeTab(id, in: &workspace, host: host)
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
        workspace.tabs[index].relay?.attachTries = 0

        // A find bar that was opened since the person asked searched the view that
        // is gone now.
        let effects = endSearch(ofTabAt: index, in: &workspace)

        switch relay.phase {
        case .attached, .detached, .reconnecting:
            workspace.tabs[index].relay?.phase = .attached

            return effects

        // A tab whose session is gone got a view to say so in, and stays lost.
        case .lost:
            return effects

        case .rejoining, .unattached:
            workspace.tabs[index].relay?.phase = .attached

            // A catalog's tab has its status from its agent already.
            guard workspace.catalog == nil else {
                setTitle(title ?? "", ofTabAt: index, in: &workspace)

                return effects
            }

            return effects
                + takeWhatTheSessionKept(title: title, status: status, forTabAt: index, in: &workspace, config: config, host: host)
        }

    case .detached:
        guard workspace.tabs[index].relay?.phase == .attached else {
            return []
        }

        workspace.tabs[index].relay?.phase = .detached

        return endSearch(ofTabAt: index, in: &workspace)

    case .sessionLost(let loss):
        // A catalog's holder that does not listen yet is attached to again.
        if workspace.catalog != nil {
            return attachAgainLater(tabAt: index, in: &workspace, after: loss, onAMac: host.machine?.isMac == true)
        }

        // Only a session that is known to be gone is replaced: on another machine
        // that is one whose machine answered, and has no such session. And only
        // where a new one can be started.
        if workspace.tabs[index].relay?.phase == .rejoining, loss.saysTheSessionIsGone, let place = host.place {
            return replaceSessionThatIsGone(ofTabAt: index, in: &workspace, host: host, on: place)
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
    config: Config,
    host: WorkspaceHost
) -> [TabsEffect] {
    let seenBefore = workspace.tabs[index].relay?.outcomeSeenBefore

    workspace.tabs[index].relay?.outcomeSeenBefore = nil

    setTitle(title ?? "", ofTabAt: index, in: &workspace)
    record(status, onTabAt: index, in: &workspace, isNewActivity: true)

    if let seenBefore, status?.activity == seenBefore {
        workspace.tabs[index].outcomeWasSeen = true
    }

    return followClaudeSession(ofTabAt: index, in: &workspace, config: config, host: host, isNewActivity: true)
}

/// A tab came back from the last launch, and the session it ran in is gone: its shell
/// ended while the app was closed, the Mac restarted, or macOS ended what the app had
/// left running. The tab gets what a tab without a session gets at launch: a fresh
/// shell, the app's on this Mac, where its last one was, and the Claude Code session
/// it was saved with is brought back there, once it is known whether it can be
/// resumed. A catalog's tab never comes here: its agent starts it again.
///
/// On another machine the new session is started there, behind the relay as every
/// tab there is, in the home folder, and nothing is brought back in it.
private nonisolated func replaceSessionThatIsGone(
    ofTabAt index: Int,
    in workspace: inout Workspace,
    host: WorkspaceHost,
    on place: SessionPlace
) -> [TabsEffect] {
    let id = workspace.tabs[index].id

    workspace.tabs[index].relay = host.tabsAreAlwaysSessions ? TabRelay() : nil
    workspace.tabs[index].title = nil
    workspace.tabs[index].status = nil
    workspace.tabs[index].outcomeWasSeen = false

    if !host.tracksClaudeSessions {
        workspace.tabs[index].claudeSession = nil
    }

    if !host.knowsTabDirectories {
        workspace.tabs[index].directory = nil
    }

    let tab = workspace.tabs[index]
    var effects: [TabsEffect] = [.endSession(id), .startSession(id, tab.shellKind, on: place)]

    if let session = tab.claudeSession {
        effects.append(.checkClaudeSession(id, session))
    }

    return effects
}

/// The person asked to try a tab on another machine again. Only a tab that says it
/// lost its session there is tried, and only on a machine that can be worked on.
///
/// A session that may run, whose machine or connection was the trouble, is connected
/// to again: the tab goes back to finding its session, and what follows is what
/// follows a launch. Should the machine answer that the session is gone, the tab gets
/// a new one then. A session that could not be started is started anew, under a new
/// name. What is left of the try before is let go of first.
///
/// Not private: the workspaces reducer tries every tab of a machine again with it.
nonisolated func reconnect(tab id: WorkspaceTab.ID, in workspace: inout Workspace, host: WorkspaceHost) -> [TabsEffect] {
    if workspace.catalog != nil {
        return attachAgain(tab: id, in: &workspace, on: host.place)
    }

    guard let machine = host.machine, let index = workspace.tabs.firstIndex(id: id) else {
        return []
    }

    guard case .lost(let loss) = workspace.tabs[index].relay?.phase else {
        return []
    }

    guard loss.canBeTriedAgain else {
        return []
    }

    // A session that could not be started is not there to find: one is started anew.
    if case .couldNotStart = loss {
        return startAnew(tabAt: index, in: &workspace, on: machine)
    }

    guard let session = workspace.tabs[index].relay?.session else {
        return startAnew(tabAt: index, in: &workspace, on: machine)
    }

    let effects = park(tabAt: index, in: &workspace)

    return effects + [.rejoinSession(id, session, on: .machine(machine))]
}


/// A catalog's tab that could not attach to its session. The agent tells a session
/// before its holder listens, so while the tab is still attaching, and nobody
/// listened or answered, it lets go of what it had and tries again a moment later, a
/// limited number of times in a row. Then, and for any other loss, it says what
/// happened, as any tab on the relay does. No session of another kind is ever
/// started in its place.
private nonisolated func attachAgainLater(tabAt index: Int, in workspace: inout Workspace, after loss: SessionLoss, onAMac: Bool) -> [TabsEffect] {
    if onAMac, let effects = reconnectLater(tabAt: index, in: &workspace, after: loss) {
        return effects
    }

    let relay = workspace.tabs[index].relay
    let mayNotListenYet = loss == .unreachable || loss == .noAnswer

    guard relay?.phase == .rejoining, mayNotListenYet, (relay?.attachTries ?? 0) < TabRelay.attachTriesAtMost else {
        return loseSession(ofTabAt: index, in: &workspace, to: loss)
    }

    let id = workspace.tabs[index].id

    workspace.tabs[index].relay?.attachTries += 1

    return [.letGoOfSession(id), .reattachLater(id)]
}

/// A Mac's tab whose connection to its holder ended without a word from the session,
/// over `ssh`: the network went, or the connection it rode was ended. That is never
/// a loss: the holder is taken to run on, and the tab waits to attach again, its last
/// screen dimmed and taking no typing (`reconnecting`), a moment from now, which
/// attaches it only while its Mac's agent answers, and otherwise once it answers
/// again. One that had no view waits to be shown again (`unattached`), and one that
/// waits already stays as it is. A tab still attaching that is not reached waits as
/// well, a limited number of times in a row. `nil` for what is no such end.
private nonisolated func reconnectLater(tabAt index: Int, in workspace: inout Workspace, after loss: SessionLoss) -> [TabsEffect]? {
    guard let relay = workspace.tabs[index].relay else {
        return nil
    }

    let id = workspace.tabs[index].id

    switch (relay.phase, loss) {
    case (.reconnecting, _):
        return []

    case (.attached, .connectionLost):
        workspace.tabs[index].relay?.phase = .reconnecting

        return [.refuseTyping(id), .reattachLater(id)]

    case (.detached, .connectionLost):
        workspace.tabs[index].relay?.phase = .unattached

        return [.letGoOfSession(id)]

    case (.rejoining, .connectionLost), (.rejoining, .couldNotReach):
        guard relay.attachTries < TabRelay.attachTriesAtMost else {
            return nil
        }

        workspace.tabs[index].relay?.phase = .reconnecting
        workspace.tabs[index].relay?.attachTries += 1

        return [.reattachLater(id)]

    default:
        return nil
    }
}

/// Attaches a catalog's tab to its session again when it waits for its holder to
/// listen; one that lost it waits to be shown again, as a tab not attached yet. One
/// that is attached, or not shown yet, is left alone.
private nonisolated func attachAgain(tab id: WorkspaceTab.ID, in workspace: inout Workspace, on place: SessionPlace?) -> [TabsEffect] {
    guard let place, let index = workspace.tabs.firstIndex(id: id), let relay = workspace.tabs[index].relay, let session = relay.session else {
        return []
    }

    switch relay.phase {
    case .rejoining:
        return [.rejoinSession(id, session, on: place)]

    // Back to waiting: the window attaches it when it is in front, or starts its
    // session again first when the catalog says it ended.
    case .lost:
        let effects = park(tabAt: index, in: &workspace)

        workspace.tabs[index].relay?.phase = .unattached

        return effects

    // Attached again once its Mac is reached (`attachReconnectingTabs`).
    case .unattached, .attached, .detached, .reconnecting:
        return []
    }
}

/// Gives a tab on another machine a new session there in place of whatever it had,
/// which is let go of.
private nonisolated func startAnew(tabAt index: Int, in workspace: inout Workspace, on machine: RemoteMachine) -> [TabsEffect] {
    let id = workspace.tabs[index].id
    let effects = endSearch(ofTabAt: index, in: &workspace)

    workspace.tabs[index].relay = TabRelay()
    workspace.tabs[index].title = nil
    workspace.tabs[index].status = nil
    workspace.tabs[index].outcomeWasSeen = false

    return effects + [.letGoOfSession(id), .startSession(id, .relayed, on: .machine(machine))]
}

/// Puts a tab on the relay back to where a tab is that comes back from the last
/// launch: it has a session to find again, and no terminal view, which is let go of
/// with the connection. Its shell runs on where it is.
///
/// What its program had come to, when the person had seen it, is kept, so that
/// finding the session again does not mark the tab for what is no news. What the
/// program reported is dropped: the session says it again when it is found. A tab
/// that is not on the relay is left alone.
///
/// No action does only this, so it is not private: the workspaces reducer parks the
/// tabs of a machine that cannot be worked on any more.
///
/// - Returns: The effects that close the tab's find bar and let go of its session.
nonisolated func park(tabAt index: Int, in workspace: inout Workspace) -> [TabsEffect] {
    guard workspace.tabs[index].relay != nil else {
        return []
    }

    let id = workspace.tabs[index].id
    let seen = workspace.tabs[index].seenOutcome
    let effects = endSearch(ofTabAt: index, in: &workspace)

    workspace.tabs[index].relay?.phase = .rejoining
    workspace.tabs[index].relay?.outcomeSeenBefore = seen
    workspace.tabs[index].status = nil
    workspace.tabs[index].outcomeWasSeen = false

    return effects + [.letGoOfSession(id)]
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
    host: WorkspaceHost,
    isNewActivity: Bool
) -> [TabsEffect] {
    let tab = workspace.tabs[index]

    // On another machine nothing is asked: Claude Code is listed on this Mac, and
    // what runs there is not on its list (#20).
    guard tracksClaude(in: workspace, host), config.restoresClaudeSessions, tab.isRunningClaudeCode else {
        workspace.tabs[index].claudeSession = nil

        return []
    }

    let mayBeNew = tab.claudeSession == nil || isNewActivity || tab.status?.activity == .idle

    return mayBeNew ? [.findClaudeSession(tab.id, known: tab.claudeSession)] : []
}

/// Whether the directory a tab's shell is in is known: a catalog's agent tells it of
/// each of its sessions, wherever its Mac is, and this Mac knows its own shells'.
private nonisolated func knowsDirectories(of workspace: Workspace, _ host: WorkspaceHost) -> Bool {
    workspace.catalog != nil || host.knowsTabDirectories
}

/// Whether the window looks up, keeps and brings back the Claude Code session of a
/// tab: not a catalog's, whose agent does (`CatalogSession.claude`).
private nonisolated func tracksClaude(in workspace: Workspace, _ host: WorkspaceHost) -> Bool {
    workspace.catalog == nil && host.tracksClaudeSessions
}
