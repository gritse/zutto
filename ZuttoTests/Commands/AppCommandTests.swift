//
//  AppCommandTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient

/// The commands by their names in the config, what each one sends to the store, and when it does something.
struct AppCommandTests {
    @Test(arguments: [
        ("new_tab", AppCommand.newTab),
        ("new_workspace", .newWorkspace),
        ("close_tab", .closeTab),
        ("close_tab:this", .closeTab),
        ("close_tab:other", .closeOtherTabs),
        ("close_tab:right", .closeTabsToTheRight),
        ("close_workspace", .closeWorkspace),
        ("close_window", .closeWindow),
        ("toggle_sidebar", .toggleSidebar),
        ("clear_screen", .clearScreen),
        ("show_context_menu", .showContextMenu),
        ("next_tab", .nextTab),
        ("previous_tab", .previousTab),
        ("goto_tab:1", .goToTab(1)),
        ("goto_tab:8", .goToTab(8)),
        ("last_tab", .lastTab),
        ("next_workspace", .nextWorkspace),
        ("previous_workspace", .previousWorkspace),
        ("reload_config", .reloadConfig),
        ("open_settings", .openSettings),
        ("open_config", .openConfig),
        ("import_claude_sessions", .importClaudeSessions),
        ("configure_with_claude", .configureWithClaude),
        ("start_search", .startSearch),
        ("end_search", .endSearch),
        ("search_selection", .searchSelection),
        ("navigate_search:next", .navigateSearch(.next)),
        ("navigate_search:previous", .navigateSearch(.previous)),
        ("reattach_tab", .reattachTab),
        ("detach_tab", .detachTab),
        ("reconnect_tab", .reconnectTab),
        ("end_all_sessions", .endEverything),
        ("restart_outdated_sessions", .renewSessions),
        ("check_for_updates", .checkForUpdates),
    ])
    func commandIsReadByItsConfigName(name: String, command: AppCommand) {
        #expect(AppCommand(configName: name) == command)
    }

    @Test(arguments: ["", "newtab", "goto_tab", "goto_tab:", "goto_tab:0", "goto_tab:9", "goto_tab:two", "quit", "close_tab:", "close_tab:left", "close_tab:all", "navigate_search", "navigate_search:latest", "search"])
    func unknownNameIsNoCommand(name: String) {
        #expect(AppCommand(configName: name) == nil)
    }

    // MARK: What a command sends

    /// Two workspaces. The second is selected and has three tabs, the second of them
    /// selected, on the relay, with a find bar that holds a search text: every command
    /// does something.
    private func makeWindow() -> WorkspacesState {
        var workspace = Workspace.sample(id: 2, tabs: [1, 2, 3], selected: 2)

        workspace.tabs[1].search = TabSearch(text: "error")
        workspace.tabs[1].relay = TabRelay()

        return WorkspacesState(workspaces: [.sample(id: 1, tabs: [1], selected: 1), workspace], selection: 2)
    }

    @Test(arguments: [
        (AppCommand.newTab, WorkspacesAction.tabs(.newTab, in: 2)),
        (.newWorkspace, .addWorkspace),
        (.closeTab, .tabs(.tab(tabID(2, 2), .closeRequested), in: 2)),
        (.closeOtherTabs, .tabs(.tab(tabID(2, 2), .closeOthersRequested), in: 2)),
        (.closeTabsToTheRight, .tabs(.tab(tabID(2, 2), .closeToTheRightRequested), in: 2)),
        (.closeWorkspace, .workspace(2, .closeRequested)),
        (.closeWindow, .closing(.windowCloseRequested)),
        (.toggleSidebar, .toggleSidebar),
        (.clearScreen, .tabs(.clearScreen, in: 2)),
        (.showContextMenu, .tabs(.showContextMenu, in: 2)),
        (.nextTab, .tabs(.selectNextTab, in: 2)),
        (.previousTab, .tabs(.selectPreviousTab, in: 2)),
        (.goToTab(3), .tabs(.goToTab(3), in: 2)),
        (.lastTab, .tabs(.selectLastTab, in: 2)),
        (.nextWorkspace, .selectNextWorkspace),
        (.previousWorkspace, .selectPreviousWorkspace),
        (.reloadConfig, .config(.reloadRequested)),
        (.openSettings, .settings(.openRequested)),
        (.openConfig, .config(.openRequested)),
        (.importClaudeSessions, .claudeImport(.requested)),
        (.configureWithClaude, .claudeSkill(.requested)),
        (.startSearch, .tabs(.search(.start, in: tabID(2, 2)), in: 2)),
        (.endSearch, .tabs(.search(.end, in: tabID(2, 2)), in: 2)),
        (.searchSelection, .tabs(.search(.useSelection, in: tabID(2, 2)), in: 2)),
        (.navigateSearch(.next), .tabs(.search(.navigate(.next), in: tabID(2, 2)), in: 2)),
        (.navigateSearch(.previous), .tabs(.search(.navigate(.previous), in: tabID(2, 2)), in: 2)),
        (.reattachTab, .tabs(.tab(tabID(2, 2), .reattach), in: 2)),
        (.detachTab, .tabs(.tab(tabID(2, 2), .detach), in: 2)),
    ])
    func commandSendsItsActionForTheSelectedWorkspaceAndTab(command: AppCommand, action: WorkspacesAction) {
        #expect(command.action(in: makeWindow()) == action)
    }

    @Test func newTabWithoutASelectedWorkspaceAddsAWorkspace() {
        var window = makeWindow()

        window.selection = nil

        #expect(AppCommand.newTab.action(in: window) == .addWorkspace)
    }

    @Test func closeTabInAWorkspaceWithoutTabsAsksToCloseThatWorkspace() {
        var window = makeWindow()

        window.workspaces[1] = .sample(id: 2)

        #expect(AppCommand.closeTab.action(in: window) == .workspace(2, .closeRequested))
    }

    @Test func closeTabInTheOnlyWorkspaceWithoutTabsAsksToCloseTheWindow() {
        let window = WorkspacesState(workspaces: [.sample(id: 1)], selection: 1)

        #expect(AppCommand.closeTab.action(in: window) == .closing(.windowCloseRequested))
    }

    @Test func closeTabWithoutASelectedWorkspaceAsksToCloseTheWindow() {
        var window = makeWindow()

        window.selection = nil

        #expect(AppCommand.closeTab.action(in: window) == .closing(.windowCloseRequested))
    }

    @Test(arguments: [
        AppCommand.closeOtherTabs, .closeTabsToTheRight, .closeWorkspace, .clearScreen, .nextTab, .previousTab,
        .goToTab(1), .lastTab, .startSearch, .endSearch, .searchSelection, .navigateSearch(.next),
    ])
    func commandThatWouldDoNothingSendsNothing(command: AppCommand) {
        var window = makeWindow()

        window.selection = nil

        #expect(command.action(in: window) == nil)
    }

    @Test func findCommandLeavesTheSearchOfATabThatIsNotSelectedAlone() {
        var window = makeWindow()

        // The find bar is in the second tab, and the first is selected.
        window.workspaces[1].selectedTab = tabID(2, 1)

        #expect(AppCommand.endSearch.action(in: window) == nil)
        #expect(AppCommand.navigateSearch(.next).action(in: window) == nil)
        #expect(AppCommand.startSearch.action(in: window) == .tabs(.search(.start, in: tabID(2, 1)), in: 2))
    }

    // MARK: Enabled or greyed out

    @Test func everyCommandThereIsIsCounted() {
        let named: Set<AppCommand> = [
            .newTab, .newWorkspace, .newFolder, .closeTab, .closeOtherTabs, .closeTabsToTheRight, .closeWorkspace, .closeWindow,
            .toggleSidebar, .clearScreen, .showContextMenu, .nextTab, .previousTab, .lastTab, .nextWorkspace, .previousWorkspace,
            .reloadConfig, .openSettings, .openConfig, .importClaudeSessions, .configureWithClaude, .startSearch, .endSearch, .searchSelection,
            .navigateSearch(.next), .navigateSearch(.previous), .reattachTab, .detachTab, .reconnectTab,
            .endEverything, .renewSessions, .checkForUpdates,
            .newSplit(.right), .newSplit(.down), .newSplit(.left), .newSplit(.up), .goToSplit(.previous), .goToSplit(.next),
            .goToSplit(.left), .goToSplit(.right), .goToSplit(.up), .goToSplit(.down),
            .movePane(.left), .movePane(.right), .movePane(.up), .movePane(.down), .movePaneToNewTab, .unsplitAll,
        ]

        #expect(AppCommand.all == named.union(AppCommand.tabPositions.map(AppCommand.goToTab)))
    }

    @Test func enabledCommandsAreTheOnesThatWouldDoSomething() {
        let state = makeState(tabs: 2)

        #expect(state.enabledCommands == AppCommand.all.filter { $0.isEnabled(in: state) })
        #expect(state.enabledCommands.contains(.nextTab))
        #expect(state.enabledCommands.contains(.goToTab(2)))
        #expect(!state.enabledCommands.contains(.goToTab(3)))
        #expect(!state.enabledCommands.contains(.endSearch))
    }

    /// A state with one selected workspace holding this many tabs, the first one selected.
    private func makeState(tabs count: Int) -> WorkspacesState {
        let workspace = Workspace.sample(tabs: Array(1..<count + 1), selected: count > 0 ? 1 : nil)

        return WorkspacesState(workspaces: [workspace], selection: 1)
    }

    @Test(arguments: [AppCommand.newTab, .closeTab, .closeWindow, .toggleSidebar, .reloadConfig, .openSettings, .openConfig])
    func commandThatAlwaysDoesSomethingIsAlwaysEnabled(command: AppCommand) {
        #expect(command.isEnabled(in: WorkspacesState()))
        #expect(command.isEnabled(in: makeState(tabs: 3)))
    }

    @Test(arguments: [FrontWindow.settings, .other])
    func onlyWhatIsNotAboutTheWindowBehindWorksFromAnotherOne(front: FrontWindow) {
        var window = makeWindow()

        window.updates.canCheck = true
        window.frontWindow = front

        #expect(window.enabledCommands == [.closeTab, .closeWindow, .openSettings, .openConfig, .reloadConfig, .checkForUpdates])
    }

    /// They are the app's: with Zutto's window in the Dock they are chosen all the same,
    /// and none of them does anything to what the window shows.
    @Test func onlyWhatIsTheAppsWorksWithoutAWindow() {
        #expect(AppCommand.worksWithoutWindow == [.openSettings, .openConfig, .reloadConfig, .checkForUpdates])

        for command in AppCommand.worksWithoutWindow {
            var window = makeWindow()

            window.updates.canCheck = true
            window.frontWindow = nil

            #expect(window.enabledCommands == AppCommand.worksWithoutWindow)

            let before = window

            workspacesReduce(state: &window, command: command)

            #expect(command.isEnabled(in: before))
            #expect(window.workspaces == before.workspaces && window.selection == before.selection, "\(command.title)")
        }
    }

    @Test(arguments: [AppCommand.closeTab, .closeWindow], [
        (FrontWindow.settings, WorkspacesAction.settings(.closeRequested)), (.other, .otherWindowCloseRequested),
    ])
    func closingWhileAnotherWindowIsInFrontClosesThatOne(command: AppCommand, front: (window: FrontWindow, action: WorkspacesAction)) {
        var window = makeWindow()

        window.frontWindow = front.window

        #expect(command.action(in: window) == front.action)

        // Also with nothing left in Zutto's own.
        window.workspaces = []
        window.selection = nil

        #expect(command.action(in: window) == front.action)
    }

    @Test func closeWorkspaceNeedsASelectedWorkspace() {
        var unselected = makeState(tabs: 1)

        unselected.selection = nil

        #expect(AppCommand.closeWorkspace.isEnabled(in: makeState(tabs: 0)))
        #expect(!AppCommand.closeWorkspace.isEnabled(in: unselected))
        #expect(!AppCommand.closeWorkspace.isEnabled(in: WorkspacesState()))
    }

    @Test func clearScreenNeedsASelectedTab() {
        #expect(AppCommand.clearScreen.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.clearScreen.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.nextTab, .previousTab])
    func steppingThroughTabsNeedsTwoTabs(command: AppCommand) {
        #expect(command.isEnabled(in: makeState(tabs: 2)))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: makeState(tabs: 0)))
    }

    @Test func goingToATabNeedsATabAtThatPosition() {
        #expect(AppCommand.goToTab(3).isEnabled(in: makeState(tabs: 3)))
        #expect(!AppCommand.goToTab(3).isEnabled(in: makeState(tabs: 2)))
        #expect(AppCommand.goToTab(1).isEnabled(in: makeState(tabs: 1)))
    }

    @Test func closingOtherTabsNeedsAnotherTab() {
        #expect(AppCommand.closeOtherTabs.isEnabled(in: makeState(tabs: 2)))
        #expect(!AppCommand.closeOtherTabs.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.closeOtherTabs.isEnabled(in: makeState(tabs: 0)))
    }

    @Test func closingTabsToTheRightNeedsATabAfterTheSelectedOne() {
        var lastSelected = makeState(tabs: 3)

        lastSelected.workspaces[0].selectedTab = tabID(3)

        #expect(AppCommand.closeTabsToTheRight.isEnabled(in: makeState(tabs: 3)))
        #expect(!AppCommand.closeTabsToTheRight.isEnabled(in: lastSelected))
        #expect(!AppCommand.closeTabsToTheRight.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.closeTabsToTheRight.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.startSearch, .searchSelection])
    func startingASearchNeedsASelectedTab(command: AppCommand) {
        #expect(command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: makeState(tabs: 0)))
    }

    // MARK: A tab on the relay

    /// A state with one tab, the selected one, which is on the relay as `relay` says,
    /// or not on it.
    private func makeState(relay: TabRelay?) -> WorkspacesState {
        var state = makeState(tabs: 1)

        state.workspaces[0].tabs[0].relay = relay

        return state
    }

    /// With a view or without one: that is how a detached tab gets its view back.
    @Test func reattachingNeedsASelectedTabOnTheRelay() {
        #expect(AppCommand.reattachTab.isEnabled(in: makeState(relay: TabRelay())))
        #expect(AppCommand.reattachTab.isEnabled(in: makeState(relay: TabRelay(phase: .detached))))
        #expect(!AppCommand.reattachTab.isEnabled(in: makeState(relay: nil)))
        #expect(!AppCommand.reattachTab.isEnabled(in: makeState(tabs: 0)))
    }

    @Test func detachingNeedsASelectedTabOnTheRelayThatHasAView() {
        #expect(AppCommand.detachTab.isEnabled(in: makeState(relay: TabRelay())))
        #expect(!AppCommand.detachTab.isEnabled(in: makeState(relay: TabRelay(phase: .detached))))
        #expect(!AppCommand.detachTab.isEnabled(in: makeState(relay: nil)))
        #expect(!AppCommand.detachTab.isEnabled(in: makeState(tabs: 0)))
    }

    /// A tab whose session is gone has nobody to ask for a view or to give one up
    /// to, and neither has one that is still coming back from the last launch.
    @Test(arguments: [TabRelayPhase.lost(.sessionEnded), .lost(.replaced), .rejoining])
    func relayCommandsAreGreyedOutOnATabThatIsNotConnectedToItsSession(phase: TabRelayPhase) {
        #expect(!AppCommand.reattachTab.isEnabled(in: makeState(relay: TabRelay(phase: phase))))
        #expect(!AppCommand.detachTab.isEnabled(in: makeState(relay: TabRelay(phase: phase))))
    }

    /// The view of a tab whose session is gone says what happened, and can be
    /// searched. A tab that is coming back has no view yet.
    @Test(arguments: [AppCommand.startSearch, .searchSelection])
    func startingASearchWorksOnATabThatLostItsSessionAndNotOnOneThatIsComingBack(command: AppCommand) {
        #expect(command.isEnabled(in: makeState(relay: TabRelay(phase: .lost(.sessionEnded)))))
        #expect(!command.isEnabled(in: makeState(relay: TabRelay(phase: .rejoining))))
    }

    /// The commands follow the selected tab, not any tab on the relay.
    @Test func relayCommandsAreGreyedOutOnATabThatIsNotOnTheRelay() {
        var state = makeState(tabs: 2)

        state.workspaces[0].tabs[1].relay = TabRelay()

        #expect(!AppCommand.reattachTab.isEnabled(in: state))
        #expect(AppCommand.reattachTab.action(in: state) == nil)
        #expect(AppCommand.detachTab.action(in: state) == nil)

        state.workspaces[0].selectedTab = tabID(2)

        #expect(AppCommand.reattachTab.isEnabled(in: state))
        #expect(AppCommand.detachTab.isEnabled(in: state))
    }

    /// SwiftTerm searches in the terminal view, and a detached tab has none.
    @Test(arguments: [AppCommand.startSearch, .searchSelection])
    func startingASearchNeedsATabWithAView(command: AppCommand) {
        #expect(command.isEnabled(in: makeState(relay: TabRelay())))
        #expect(!command.isEnabled(in: makeState(relay: TabRelay(phase: .detached))))
    }

    /// Clearing goes through the tab's session, which a detached tab has too.
    @Test func clearScreenWorksOnADetachedTab() {
        #expect(AppCommand.clearScreen.isEnabled(in: makeState(relay: TabRelay(phase: .detached))))
    }

    @Test func relayCommandsShowWithTheCatalogOrWhileATabIsOnTheRelay() {
        var plain = makeState(tabs: 1)
        var withCatalog = makeState(tabs: 1)
        var withTab = makeState(tabs: 2)

        withCatalog.catalog.machines[.thisMac] = MachineCatalog()
        withTab.workspaces[0].tabs[1].relay = TabRelay(phase: .detached)

        #expect(!plain.showsRelayCommands)
        #expect(withCatalog.showsRelayCommands)
        #expect(withTab.showsRelayCommands)

        // The last tab on the relay closes, without the catalog: the commands go.
        withTab.workspaces[0].tabs.removeLast()
        plain.workspaces.append(.sample(id: 2, tabs: [1], selected: 1))
        plain.workspaces[1].tabs[0].relay = TabRelay()

        #expect(!withTab.showsRelayCommands)
        #expect(plain.showsRelayCommands)
    }

    // MARK: A tab on another machine

    /// A window whose one workspace is on the playground, with one tab, the selected
    /// one, which is where `phase` says with its session.
    private func makeRemoteState(_ phase: TabRelayPhase, listed: [RemoteMachine] = [.sample(name: "Playground")]) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1, machine: "Playground")
        state.workspaces[0].tabs[0].relay = TabRelay(phase: phase)
        state.remotes.machines = listed

        return state
    }

    /// Trying again helps a tab whose machine, program or connection was the trouble.
    @Test(arguments: [
        SessionLoss.couldNotStart(.hostNotReached(reason: "")),
        .couldNotStart(.agentMissing(.linux)),
        .couldNotReach(.hostNotReached(reason: "")),
        .connectionLost,
        .noAnswer,
    ])
    func reconnectingIsOfferedForATabThatLostItsSessionOnAMachineInAWayThatCanMend(loss: SessionLoss) {
        let state = makeRemoteState(.lost(loss))

        #expect(AppCommand.reconnectTab.isEnabled(in: state))
        #expect(AppCommand.reconnectTab.action(in: state) == .tabs(.tab(tabID(1, 1), .reconnect), in: 1))
        #expect(state.enabledCommands.contains(.reconnectTab))
    }

    @Test(arguments: [
        TabRelayPhase.attached,
        .detached,
        .rejoining,
        .lost(.sessionEnded),
        .lost(.unreachable),
        .lost(.replaced),
        .lost(.protocolError),
        .lost(.otherVersion),
    ])
    func reconnectingIsGreyedOutForATabThatHasItsSessionOrLostItForGood(phase: TabRelayPhase) {
        let state = makeRemoteState(phase)

        #expect(!AppCommand.reconnectTab.isEnabled(in: state))
        #expect(AppCommand.reconnectTab.action(in: state) == nil)
    }

    /// Nothing can be tried on a machine that cannot be worked on.
    @Test(arguments: [[RemoteMachine](), [.sample(name: "Playground", isEnabled: false)]])
    func reconnectingIsGreyedOutWhileTheMachineCannotBeWorkedOn(listed: [RemoteMachine]) {
        #expect(!AppCommand.reconnectTab.isEnabled(in: makeRemoteState(.lost(.connectionLost), listed: listed)))
    }

    /// A tab on this Mac has nothing to connect to again, whatever became of its session.
    @Test func reconnectingIsGreyedOutForATabOnThisMac() {
        #expect(!AppCommand.reconnectTab.isEnabled(in: makeState(relay: TabRelay(phase: .lost(.noAnswer)))))
        #expect(!AppCommand.reconnectTab.isEnabled(in: makeState(relay: nil)))
        #expect(!AppCommand.reconnectTab.isEnabled(in: makeState(tabs: 0)))
    }

    /// Whoever lists no machine never sees the command: the menu has it only while a
    /// workspace is on one.
    @Test func menuShowsTheRemoteCommandOnlyWhileAWorkspaceIsOnAMachine() {
        var state = makeState(tabs: 1)

        #expect(!state.showsRemoteCommands)

        state.remotes.machines = [.sample(name: "Playground")]

        #expect(!state.showsRemoteCommands)

        state.workspaces.append(.sample(id: 2, tabs: [1], selected: 1, machine: "Playground"))

        #expect(state.showsRemoteCommands)

        // Also while its machine cannot be worked on: the item is there, greyed out.
        state.remotes.machines = []

        #expect(state.showsRemoteCommands)
    }

    @Test func reconnectingHasNoDefaultKeyAndTakesOneFromTheConfig() {
        #expect(Keybindings()[.reconnectTab] == nil)
        #expect(Keybindings(lines: ["cmd+shift+y=reconnect_tab"])[.reconnectTab] != nil)
        #expect(String(localized: AppCommand.reconnectTab.title) == "Reconnect Tab")
    }

    @Test func restartingSessionsFromBeforeTheUpdateHasNoDefaultKeyAndTakesOneFromTheConfig() {
        #expect(Keybindings()[.renewSessions] == nil)
        #expect(Keybindings(lines: ["cmd+shift+u=restart_outdated_sessions"])[.renewSessions] != nil)
        #expect(String(localized: AppCommand.renewSessions.title) == "Restart Sessions From Before the Update…")
        #expect(AppCommand.renewSessions.action(in: WorkspacesState()) == nil)
        #expect(!WorkspacesState().showsRenewSessionsCommand)
    }

    @Test func relayCommandsHaveNoDefaultKey() {
        #expect(Keybindings()[.reattachTab] == nil)
        #expect(Keybindings()[.detachTab] == nil)
        #expect(Keybindings(lines: ["cmd+shift+r=reattach_tab"])[.reattachTab] != nil)
    }

    @Test func hidingTheFindBarNeedsOneThatIsOpen() {
        var searching = makeState(tabs: 1)

        searching.workspaces[0].tabs[0].search = TabSearch()

        #expect(AppCommand.endSearch.isEnabled(in: searching))
        #expect(!AppCommand.endSearch.isEnabled(in: makeState(tabs: 1)))
    }

    @Test(arguments: [AppCommand.navigateSearch(.next), .navigateSearch(.previous)])
    func goingThroughMatchesNeedsASearchText(command: AppCommand) {
        var searching = makeState(tabs: 1)

        searching.workspaces[0].tabs[0].search = TabSearch(text: "error")

        var empty = makeState(tabs: 1)

        empty.workspaces[0].tabs[0].search = TabSearch()

        #expect(command.isEnabled(in: searching))
        #expect(!command.isEnabled(in: empty))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
    }

    @Test func importingClaudeSessionsIsOfferedUnlessTheSheetIsOpen() {
        var importing = makeState(tabs: 1)

        importing.claudeImport = ClaudeImport()

        #expect(AppCommand.importClaudeSessions.isEnabled(in: WorkspacesState()))
        #expect(!AppCommand.importClaudeSessions.isEnabled(in: importing))

        // While the first launch still asks whether there is anything to offer, there is no sheet.
        importing.claudeImport = ClaudeImport(phase: .probing)

        #expect(AppCommand.importClaudeSessions.isEnabled(in: importing))
        #expect(Keybindings()[.importClaudeSessions] == nil)
    }

    @Test func lastTabNeedsATab() {
        #expect(AppCommand.lastTab.isEnabled(in: makeState(tabs: 1)))
        #expect(!AppCommand.lastTab.isEnabled(in: makeState(tabs: 0)))
    }

    @Test(arguments: [AppCommand.nextWorkspace, .previousWorkspace])
    func steppingThroughWorkspacesNeedsTwoWorkspaces(command: AppCommand) {
        var two = makeState(tabs: 1)

        two.workspaces.append(.sample(id: 2))

        #expect(command.isEnabled(in: two))
        #expect(!command.isEnabled(in: makeState(tabs: 1)))
        #expect(!command.isEnabled(in: WorkspacesState()))
    }

    @Test func tabCommandsFollowTheSelectedWorkspaceOnly() {
        var state = makeState(tabs: 3)

        // A second, selected workspace without tabs.
        state.workspaces.append(.sample(id: 2))
        state.selection = 2

        #expect(!AppCommand.nextTab.isEnabled(in: state))
        #expect(!AppCommand.goToTab(1).isEnabled(in: state))
        #expect(!AppCommand.clearScreen.isEnabled(in: state))
    }
}
