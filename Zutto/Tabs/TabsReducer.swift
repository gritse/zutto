//
//  TabsReducer.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// Applies an action to the tabs of one workspace and returns the side effects it calls for.
/// This is the only place the tabs change.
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
) -> (effects: [TabsEffect], closeRequest: TabsCloseRequest?, catalogChange: CatalogTabChange?, keyboardIsThere: Bool) {
    var closeRequest: TabsCloseRequest?
    var catalogChange: CatalogTabChange?

    // A view of a pane, its terminal or its find bar, that took the keyboard focuses
    // the pane: the window gives it no keyboard then, which would take it from the
    // view (`keyboardIsThere`).
    switch action {
    case .terminal(let id, .focused), .search(.tookKeyboard, let id):
        focusPane(id, in: &workspace)

        return ([], nil, nil, true)

    default:
        break
    }

    let effects = reduce(
        workspace: &workspace,
        config: config,
        host: host,
        action: action,
        closeRequest: &closeRequest,
        catalogChange: &catalogChange
    )

    return (effects, closeRequest, catalogChange, false)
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
        // With inheriting off, or without a tab to inherit from, a new tab starts at
        // home.
        guard config.newTabsInheritDirectory, let selected = workspace.selectedTab else {
            return addTab(to: &workspace, directory: nil, catalogTab: &catalogChange)
        }

        // A catalog's agent says where each of its shells is.
        if workspace.catalog != nil {
            return addTab(to: &workspace, directory: workspace.tabs[id: selected]?.directory, catalogTab: &catalogChange)
        }

        return [.checkDirectoryForNewTab(selected)]

    case .newTabDirectoryChecked(let directory):
        // A shell that cannot say where it is yet, as one just started, leaves the
        // directory the selected tab is known to be in.
        let known = workspace.selectedTab.flatMap { workspace.tabs[id: $0]?.directory }

        return addTab(to: &workspace, directory: directory ?? known, catalogTab: &catalogChange)

    case .tab(let id, let action):
        return apply(action, toTab: id, in: &workspace, config: config, host: host, closeRequest: &closeRequest, catalogChange: &catalogChange)

    // The strip's entries are counted, a split as one: each selects the pane of its
    // entry that was focused last.
    case .goToTab(let position):
        let entries = workspace.entries

        guard entries.indices.contains(position - 1) else {
            return []
        }

        workspace.selectedTab = workspace.activePane(of: entries[position - 1])

        return []

    case .selectLastTab:
        if let last = workspace.entries.last {
            workspace.selectedTab = workspace.activePane(of: last)
        }

        return []

    case .selectNextTab:
        selectEntry(steppingBy: 1, in: &workspace)

        return []

    case .selectPreviousTab:
        selectEntry(steppingBy: -1, in: &workspace)

        return []

    case .moveTabs(let ids, let target):
        // An entry the strip moves is all of its tabs, a split's panes too.
        let moving = workspace.tabs.map(\.id).filter { tab in workspace.entry(of: tab).map { ids.contains($0.id) } ?? false }

        // The order of a catalog's tabs is the agent's, which the window asks.
        guard workspace.catalog == nil else {
            catalogChange = .move(moving, before: target)

            return []
        }

        workspace.tabs.move(ids: moving, before: target)

        return []

    case .terminal(let id, let event):
        return apply(event, toTab: id, in: &workspace, config: config, host: host)

    case .claudeSessionFound(let id, let session):
        // The answer can come after Claude Code is gone from the tab, or after the
        // setting that keeps sessions was turned off.
        guard tracksClaude(in: workspace), config.restoresClaudeSessions, workspace.tabs[id: id]?.isRunningClaudeCode == true else {
            return []
        }

        workspace.tabs[id: id]?.claudeSession = session

        return []

    case .claudeSessionChecked(let id, let canResume):
        guard tracksClaude(in: workspace), config.restoresClaudeSessions, let tab = workspace.tabs[id: id] else {
            return []
        }

        guard let command = tab.claudeSession?.command(resuming: canResume) else {
            return []
        }

        return [.enterCommand(id, command)]

    case .focusTerminal:
        return focusSelectedTerminal(in: workspace)

    case .selectPane(let focus):
        if let pane = workspace.pane(selectedBy: focus) {
            workspace.selectedTab = pane
        }

        return []

    case .search(let action, let id):
        return search(action, inTab: id, of: &workspace)

    case .clearScreen:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.clearScreen(tab)]

    case .showContextMenu:
        guard let tab = workspace.selectedTab else {
            return []
        }

        return [.showContextMenu(tab)]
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
    config: Config,
    host: WorkspaceHost,
    closeRequest: inout TabsCloseRequest?,
    catalogChange: inout CatalogTabChange?
) -> [TabsEffect] {
    switch action {
    // A tab another Zutto took is the window's to take back (`takeBack`), and is
    // left as it is here.
    case .reconnect:
        return reconnect(tab: id, in: &workspace, host: host)

    // The catalog's, which the window asks its agent for.
    case .startAgain:
        return []

    // A new pane, asked of the agent: a session beside the tab, in its directory as
    // the settings say, and the split they are a part of. Whether the tab can split
    // is the window's to say (`canSplit`).
    case .split(let direction):
        if let tab = workspace.tabs[id: id] {
            catalogChange = .newPane(beside: id, direction: direction, directory: config.splitsInheritDirectory ? tab.directory : nil)
        }

        return []

    // The strip's entry was chosen: its pane focused last, or the one focused now.
    case .select:
        if let entry = workspace.entry(of: id) {
            workspace.selectedTab = workspace.activePane(of: entry)
        }

        return []

    // A click in a pane that shows no terminal, or the pointer moving over a pane
    // when the window lets it focus one: the window gives it the keyboard.
    case .focusRequested, .pointerMoved:
        focusPane(id, in: &workspace)

        return []

    // Arranged by the agent, as the window asks it, if it changes something there.
    case .movePane(let direction):
        catalogChange = .arrange(.movePane(id, direction))

        return []

    case .movePaneToNewTab:
        catalogChange = .arrange(.movePaneToNewTab(id))

        return []

    case .unsplitAll:
        catalogChange = .arrange(.unsplit(id))

        return []

    case .merge(let other):
        catalogChange = .arrange(.merge(id, with: other))

        return []

    // The strip renames the pane of the entry that has the focus, or had it last.
    case .rename(let name):
        let id = workspace.entry(of: id).map(workspace.activePane(of:)) ?? id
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

    // The window's: a popover has the keyboard.
    case .renameBegan:
        return []

    case .renameEnded:
        return focusSelectedTerminal(in: workspace)

    case .closeRequested:
        if workspace.tabs[id: id] != nil {
            closeRequest = .tab(id)
        }

        return []

    // The strip's close button and middle click, and its menu's Close Tab: every
    // pane of the entry, with one question.
    case .closeEntryRequested:
        guard let entry = workspace.entry(of: id) else {
            return []
        }

        closeRequest = entry.isSplit ? .tabs(entry.panes, keeping: nil) : .tab(id)

        return []

    // Whole entries close around the one the command was chosen on, which stays,
    // its active pane focused when the focus was on one that closes.
    case .closeOthersRequested:
        let kept = workspace.entry(of: id).map(workspace.activePane(of:)) ?? id

        closeRequest = request(closing: workspace.tabs(otherThanEntryOf: id), keeping: kept)

        return []

    case .closeToTheRightRequested:
        let kept = workspace.entry(of: id).map(workspace.activePane(of:)) ?? id

        closeRequest = request(closing: workspace.tabs(afterEntryOf: id), keeping: kept)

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

/// Focuses a pane on screen; one that is not on screen, as a late report of a view on
/// its way out, is left alone.
private nonisolated func focusPane(_ id: WorkspaceTab.ID, in workspace: inout Workspace) {
    if workspace.shownTabs.contains(id) {
        workspace.selectedTab = id
    }
}

/// Selects the entry so many places from the focused one's in the strip, going round
/// at its ends: the pane of it that was focused last.
private nonisolated func selectEntry(steppingBy offset: Int, in workspace: inout Workspace) {
    let entries = workspace.entries
    let current = workspace.selectedTab.flatMap(workspace.entry(of:))?.id

    guard let next = entries.id(steppingFrom: current, by: offset), let entry = entries[id: next] else {
        return
    }

    workspace.selectedTab = workspace.activePane(of: entry)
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
    catalogTab: inout CatalogTabChange?
) -> [TabsEffect] {
    guard workspace.catalog == nil else {
        catalogTab = .newTab(directory: directory)

        return []
    }

    return addTab(to: &workspace, directory: directory)
}

/// Appends a tab on this Mac, selects it and asks for its shell. The shell starts in
/// `directory`, or in the home directory without one. Every other tab is a catalog's,
/// which the window does not add itself.
///
/// No action does only this, so it is not private: the workspaces reducer gives a new
/// workspace its first tab with it.
///
/// The tab is not behind the relay: this Mac's sessions are its catalog's.
nonisolated func addTab(
    to workspace: inout Workspace,
    directory: String?
) -> [TabsEffect] {
    workspace.createdTabCount += 1

    let tab = WorkspaceTab(
        id: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount),
        directory: directory
    )

    workspace.tabs.append(tab)
    workspace.selectedTab = tab.id

    return [.startSession(tab.id, tab.shellKind)]
}

/// Closes tabs without asking, and asks for their shells to end. When the selection was
/// on one of them it moves to `kept`, the tab they were closed around, when one is
/// given and still there, or else as when one tab closes. A selection on a tab that
/// stays is left where it is.
///
/// No action does this, so that no view can close a tab without the question being
/// asked: the workspaces reducer calls it once nothing runs in the tabs, or the person
/// said to close them anyway.
nonisolated func closeTabs(
    _ ids: [WorkspaceTab.ID],
    keeping kept: WorkspaceTab.ID?,
    in workspace: inout Workspace
) -> [TabsEffect] {
    let selectedCloses = workspace.selectedTab.map(ids.contains) ?? false
    let effects = ids.flatMap { closeTab($0, in: &workspace) }

    if selectedCloses, let kept, workspace.tabs[id: kept] != nil {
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

        let recent = workspace.recentTabs(goingFrom: tab.id)

        workspace.selectedTab = workspace.tabs.remove(id: tab.id, selection: workspace.selectedTab, recent: recent)
        taken.append(tab)
    }

    return (taken, effects)
}

/// Appends tabs that were taken from another workspace, each under the next number of
/// this one, and moves their sessions along: their shells keep running. A tab running
/// Claude Code is asked for its session again, under its new id, while the settings
/// keep sessions, and not in a catalog, whose agent looks it up. A workspace
/// without a selected tab selects the first tab that comes in; otherwise its selection
/// stays. A tab on the relay stays on it, attached or not.
nonisolated func receiveTabs(
    _ tabs: [WorkspaceTab],
    in workspace: inout Workspace,
    config: Config
) -> [TabsEffect] {
    var effects: [TabsEffect] = []
    var first: WorkspaceTab.ID?

    for tab in tabs {
        workspace.createdTabCount += 1

        let moved = tab.moved(to: WorkspaceTab.ID(workspace: workspace.id, number: workspace.createdTabCount))

        workspace.tabs.append(moved)
        effects.append(.moveSession(tab.id, to: moved.id))
        first = first ?? moved.id

        if tracksClaude(in: workspace), config.restoresClaudeSessions, moved.isRunningClaudeCode {
            effects.append(.findClaudeSession(moved.id, known: moved.claudeSession))
        }
    }

    if workspace.selectedTab == nil {
        workspace.selectedTab = first
    }

    return effects
}

/// Removes a tab and asks for its shell to end. The selection moves on if it was on that
/// tab: back to the one selected before it, or else to its neighbour.
private nonisolated func closeTab(_ id: WorkspaceTab.ID, in workspace: inout Workspace) -> [TabsEffect] {
    guard let tab = workspace.tabs[id: id] else {
        return []
    }

    // A pane that closes leaves the focus to another pane of its split first.
    let recent = workspace.recentTabs(goingFrom: id)

    workspace.selectedTab = workspace.tabs.remove(id: id, selection: workspace.selectedTab, recent: recent)

    // The agent ends a catalog's session, when the window asks it to close it.
    guard workspace.catalog == nil else {
        return [.letGoOfSession(id)]
    }

    return endSession(of: tab)
}

/// The effects that end what a tab on this Mac that is closed runs. Its shell is
/// ended through the tab's terminal, which for a tab on the relay tells its session.
/// A session the tab cannot speak to hears nothing of that, and is ended by its
/// process as well. A catalog's tab never comes here: its agent ends its session.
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

    // Taken by `tabsReduce` before it comes here.
    case .focused:
        return []

    case .commandEntered(let directory):
        // A shell that cannot tell where it is leaves the tab the directory it had.
        // A catalog's tab has it from its agent.
        if let directory, workspace.catalog == nil {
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

        // A view that comes to a tab that waits for its machine keeps it waiting, and
        // a tab whose session is gone got a view to say so in, and stays lost.
        workspace.tabs[index].relay?.attachment.attached()

        // A find bar that was opened since the person asked searched the view that
        // is gone now.
        let effects = endSearch(ofTabAt: index, in: &workspace)

        // Only a tab that had no view of its session before takes what the session
        // kept.
        guard relay.phase == .rejoining || relay.phase == .unattached else {
            return effects
        }

        // A catalog's tab has its status from its agent already.
        guard workspace.catalog == nil else {
            setTitle(title ?? "", ofTabAt: index, in: &workspace)

            return effects
        }

        return effects
            + takeWhatTheSessionKept(title: title, status: status, forTabAt: index, in: &workspace, config: config)

    case .detached:
        guard workspace.tabs[index].relay?.phase == .attached else {
            return []
        }

        workspace.tabs[index].relay?.phase = .detached

        return endSearch(ofTabAt: index, in: &workspace)

    case .sessionLost(let loss):
        // A catalog's holder that does not listen yet is attached to again.
        if workspace.catalog != nil {
            return attachAgainLater(tabAt: index, in: &workspace, after: loss, host: host)
        }

        // Only a session that is known to be gone is replaced.
        if workspace.tabs[index].relay?.phase == .rejoining, loss.saysTheSessionIsGone {
            return replaceSessionThatIsGone(ofTabAt: index, in: &workspace)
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
/// shell, the app's on this Mac, where its last one was, and the Claude Code session
/// it was saved with is brought back there, once it is known whether it can be
/// resumed. A catalog's tab never comes here: its agent starts it again.
private nonisolated func replaceSessionThatIsGone(
    ofTabAt index: Int,
    in workspace: inout Workspace
) -> [TabsEffect] {
    let id = workspace.tabs[index].id

    workspace.tabs[index].relay = nil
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

/// The person asked to try a catalog's tab again: one that waits for its holder to
/// listen connects again, and one that lost its session waits to be shown again, as a
/// tab not attached yet, when the window attaches it, or it says that its session
/// ended. One that is attached, or not shown yet, is left alone, and so is one that
/// waits for its machine, which attaches once that is reached
/// (`attachReconnectingTabs`). A tab outside a catalog, on this Mac, has nothing to
/// try.
///
/// Not private: the workspaces reducer tries every tab of a machine again with it.
nonisolated func reconnect(tab id: WorkspaceTab.ID, in workspace: inout Workspace, host: WorkspaceHost) -> [TabsEffect] {
    guard workspace.catalog != nil else {
        return []
    }

    return tellAttachment(ofTab: id, in: &workspace, on: host.place) { $0.tryAgain() }
}

/// The person's Take Back of a catalog's tab another Zutto took: its find bar closes,
/// it lets go of what it had, and it attaches, taking its session back, or waits to
/// be shown when that attach cannot start now.
///
/// Not private: the workspaces reducer, which knows whether the tab attaches now,
/// takes a tab back with it.
nonisolated func takeBack(tab id: WorkspaceTab.ID, in workspace: inout Workspace, host: WorkspaceHost, attachesNow: Bool) -> [TabsEffect] {
    guard workspace.catalog != nil else {
        return []
    }

    return tellAttachment(ofTab: id, in: &workspace, on: host.place) { $0.takeBack(attachesNow: attachesNow) }
}

/// No window shows the session of a catalog's tab any more, or it ended: a tab that
/// another Zutto took goes back to waiting.
///
/// Not private: the workspaces reducer frees the tabs its catalogs name with it.
nonisolated func free(tab id: WorkspaceTab.ID, in workspace: inout Workspace, host: WorkspaceHost) -> [TabsEffect] {
    guard workspace.catalog != nil else {
        return []
    }

    return tellAttachment(ofTab: id, in: &workspace, on: host.place) { $0.unshown() }
}

/// A catalog's tab lost the connection to its session. What that means is its
/// attachment's to say (`SessionAttachment.lost`): the agent tells a session before
/// its holder listens, so a tab still attaching tries again a moment later, a limited
/// number of times in a row, and a machine's tab whose connection went on the way
/// waits for its machine. For any other loss the tab says what happened, as any tab
/// on the relay does. No session of another kind is ever started in its place.
private nonisolated func attachAgainLater(tabAt index: Int, in workspace: inout Workspace, after loss: SessionLoss, host: WorkspaceHost) -> [TabsEffect] {
    guard let relay = workspace.tabs[index].relay else {
        return []
    }

    let effects = workspace.tellAttachment(ofTabAt: index, on: host.place) {
        $0.lost(loss, onAnotherMachine: host.machine != nil, tries: TabRelay.tries)
    }

    guard workspace.tabs[index].relay?.phase.loss != nil else {
        return effects
    }

    return effects + sayLoss(ofTabAt: index, in: &workspace, hadView: relay.phase.hasView)
}

/// Tells the attachment of a catalog's tab what happened, when the tab has a session
/// to find again. One that lets go of its session closes its find bar first: its
/// terminal view is let go of with the connection. Its shell runs on where it is.
/// What its program reported, and what the person had seen of it, are kept: they are
/// its agent's reports, which nothing tells again until they change
/// (`takeAgentReports`).
private nonisolated func tellAttachment(
    ofTab id: WorkspaceTab.ID,
    in workspace: inout Workspace,
    on place: SessionPlace,
    _ happened: (inout SessionAttachment) -> [SessionAttachmentEffect]
) -> [TabsEffect] {
    guard let index = workspace.tabs.firstIndex(id: id), workspace.tabs[index].relay?.session != nil else {
        return []
    }

    let effects = workspace.tellAttachment(ofTabAt: index, on: place, happened)

    guard effects.contains(.letGoOfSession(id)) else {
        return effects
    }

    return endSearch(ofTabAt: index, in: &workspace) + effects
}

/// The session of a tab outside a catalog is gone, for this reason, and no new one
/// takes its place: it went while the app runs, could not be started, or is there and
/// cannot be spoken to. The tab stays, and says so.
private nonisolated func loseSession(
    ofTabAt index: Int,
    in workspace: inout Workspace,
    to loss: SessionLoss
) -> [TabsEffect] {
    guard let relay = workspace.tabs[index].relay else {
        return []
    }

    workspace.tabs[index].relay?.phase = .lost(loss)

    return sayLoss(ofTabAt: index, in: &workspace, hadView: relay.phase.hasView)
}

/// A tab says that its session is gone. Its find bar closes, because nothing more
/// comes to find. A tab that had no terminal view asks for one, to say in what
/// happened: no session is there to paint it, and its shell hands it over as it is.
private nonisolated func sayLoss(ofTabAt index: Int, in workspace: inout Workspace, hadView: Bool) -> [TabsEffect] {
    let id = workspace.tabs[index].id
    let effects = endSearch(ofTabAt: index, in: &workspace)

    return hadView ? effects : effects + [.attachTerminal(id)]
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

    guard tracksClaude(in: workspace), config.restoresClaudeSessions, tab.isRunningClaudeCode else {
        workspace.tabs[index].claudeSession = nil

        return []
    }

    let mayBeNew = tab.claudeSession == nil || isNewActivity || tab.status?.activity == .idle

    return mayBeNew ? [.findClaudeSession(tab.id, known: tab.claudeSession)] : []
}

/// Whether the window looks up, keeps and brings back the Claude Code session of a
/// tab: not a catalog's, whose agent does (`CatalogSession.claude`).
private nonisolated func tracksClaude(in workspace: Workspace) -> Bool {
    workspace.catalog == nil
}
