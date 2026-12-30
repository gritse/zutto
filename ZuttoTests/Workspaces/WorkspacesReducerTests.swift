//
//  WorkspacesReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient

struct WorkspacesReducerTests {
    // MARK: windowAppeared

    @Test func windowOfTheOldViewAsksForTheRemoteMachinesAndThenForTheSavedLayout() {
        var state = WorkspacesState()

        state.config = .inAppView

        let before = state
        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state == before)
        #expect(effects == [.remotes(.load), .layout(.load), .ghosttyImport(.check), .claudeSkill(.checkAtLaunch), .daemon(.cleanUp(keepsLoginJob: false)), .recentDirectories(.load), .presence(.watch)])
    }

    /// With background sessions, on without a config, the daemon is looked at before
    /// the saved layout is, so that one an update of the app left behind is replaced
    /// before a tab asks it for a session.
    @Test func windowThatUsesSessionsLooksAtTheDaemonWhenItAppears() {
        var state = WorkspacesState()

        #expect(state.config.usesBackgroundSessions)

        var expected = state

        // This Mac's workspaces are then its agent's, which is connected to.
        expected.catalog.machines[.thisMac] = MachineCatalog()

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state == expected)
        #expect(effects == [.remotes(.load), .daemon(.check), .catalog(.connect(.thisMac)), .layout(.load), .ghosttyImport(.check), .claudeSkill(.checkAtLaunch), .daemon(.cleanUp(keepsLoginJob: true)), .recentDirectories(.load), .presence(.watch)])
    }

    /// The config's size wins over the one the window was last left at: the window is
    /// asked to take it when it first appears, whatever it opened at.
    @Test func windowAppearingWithASizeInTheConfigAsksTheWindowToTakeIt() {
        var state = WorkspacesState()

        state.config = .inAppView(["window-width": ["100"], "window-height": ["30"]])

        var expected = state

        expected.windowGridToApply = WindowGrid(columns: 100, rows: 30)

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state == expected)
        #expect(effects == [.remotes(.load), .layout(.load), .ghosttyImport(.check), .claudeSkill(.checkAtLaunch), .daemon(.cleanUp(keepsLoginJob: false)), .recentDirectories(.load), .presence(.watch)])
    }

    @Test func windowAppearingWithOnlyAWidthInTheConfigKeepsItsSize() {
        var state = WorkspacesState()

        state.config = .inAppView(["window-width": ["100"]])

        expect(.windowAppeared, on: &state, effects: [.remotes(.load), .layout(.load), .ghosttyImport(.check), .claudeSkill(.checkAtLaunch), .daemon(.cleanUp(keepsLoginJob: false)), .recentDirectories(.load), .presence(.watch)])
    }

    /// Once, when the window opens: the window coming back on screen leaves its size
    /// to the person.
    @Test func windowAppearingAgainDoesNotSizeItAgain() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.config = .inAppView(["window-width": ["100"], "window-height": ["30"]])
        state.layoutPhase = .loaded

        expect(.windowAppeared, on: &state)
    }

    @Test func windowThatTookItsSizeIsNotAskedAgain() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.windowGridToApply = WindowGrid(columns: 100, rows: 30)

        expect(.windowSized, on: &state) {
            $0.windowGridToApply = nil
        }
    }

    @Test func windowAppearingAgainChangesNothing() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        state.layoutPhase = .loaded

        let before = state

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: The daemon

    /// The person may come back from System Settings, where Zutto's background
    /// activity is turned on and off: the daemon is looked at again, in a window
    /// that mirrors this Mac's catalog.
    @Test func comingBackToAWindowThatMirrorsTheCatalogLooksAtTheDaemonAgain() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.catalog.machines[.thisMac] = MachineCatalog()
        state.isWindowActive = false

        expect(.windowActivityChanged(isActive: true), on: &state, effects: [.daemon(.check)]) {
            $0.isWindowActive = true
        }
    }

    /// The setting is read once, when the window first appears: a window of the old
    /// view looks at nothing, whatever the setting says later, and a tab on the relay
    /// in it is no reason either.
    @Test func comingBackToAWindowOfTheOldViewLooksAtNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.config = Config(values: ["background-sessions": ["true"]])
        state.workspaces = [.sample(id: 1, tabs: [1])]
        state.workspaces[0].tabs[0].relay = TabRelay()
        state.isWindowActive = false

        expect(.windowActivityChanged(isActive: true), on: &state) {
            $0.isWindowActive = true
        }
    }

    /// Whoever uses no sessions on this Mac has nothing asked of the system about
    /// a launch agent: not with tabs on the old view, and not with tabs on
    /// another machine alone.
    @Test func comingBackToAWindowWithoutSessionsHereLooksAtNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces = [.sample(id: 1, tabs: [1], machine: "Playground")]
        state.workspaces[0].tabs[0].relay = TabRelay()
        state.isWindowActive = false

        expect(.windowActivityChanged(isActive: true), on: &state) {
            $0.isWindowActive = true
        }
    }

    @Test func leavingTheWindowLooksAtNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        expect(.windowActivityChanged(isActive: false), on: &state) {
            $0.isWindowActive = false
        }
    }

    @Test func whetherTheDaemonCanBeUsedIsKeptAsItWasFoundOut() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        expect(.daemon(.standingChanged(.unusable(.noAnswer))), on: &state) {
            $0.daemon = .unusable(.noAnswer)
        }

        expect(.daemon(.standingChanged(.daemon)), on: &state) {
            $0.daemon = .daemon
        }
    }

    // MARK: remotes

    @Test func remoteMachinesThatWereReadAreKeptWithWhatWasLeftOut() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        let machines = [RemoteMachine.sample(name: "Playground"), .sample(name: "Build box", isEnabled: false)]

        let list = RemoteMachineList(machines: machines, problems: [.duplicateName("Playground")])

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(list)))

        #expect(state.remotes.machines == machines)
        #expect(state.remotes.problems == [.duplicateName("Playground")])

        // The machine in use is its agent's catalog, connected to; the one switched
        // off is not.
        #expect(effects == [.catalog(.connect(.machine("Playground")))])
        #expect(Set(state.catalog.machines.keys) == [.machine("Playground")])
    }

    @Test func listOfRemoteMachinesThatCouldNotBeReadIsKeptAsAFailure() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        expect(.remotes(.loadFailed(message: "not JSON")), on: &state) {
            $0.remotes.failure = "not JSON"
        }
    }

    // MARK: appearanceChanged, configLoaded

    @Test func appearanceChangeAsksForTheSettingsOfThatAppearanceAndForNothingElse() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .config(.appearanceChanged(isDark: true)))

        #expect(effects == [.config(.load(isDark: true))])
    }

    @Test func loadedConfigIsStoredAndAppliedToTheTerminals() {
        var state = WorkspacesState()
        let config = Config(values: ["font-size": ["18"]])

        let effects = workspacesReduce(state: &state, action: .config(.loaded(config)))

        #expect(state.config == config)
        #expect(effects == [.config(.apply(config)), .updates(.apply(UpdateSettings()))])
    }

    // MARK: addWorkspace

    // The samples' workspaces have no tabs, so that a new workspace is made at once, on
    // this Mac, at home: with a selected tab on this Mac, its directory is looked up
    // first (`WorkspacesNewWorkspaceTests`).

    @Test func addingWorkspaceAppendsItWithTheNextNumber() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.id) == [1, 2, 3])
        #expect(state.workspaces.last?.title == "Workspace 3")
    }

    @Test func addingWorkspaceSelectsIt() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.selection == 3)
    }

    @Test func addingWorkspaceNeverReusesTheIdOfAClosedOne() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(3), processNames: [])))
        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.id) == [1, 2, 4])
    }

    @Test func addingWorkspaceTitlesItWithTheLowestNumberNoOpenWorkspaceHas() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        state.workspaces.remove(at: 1)

        expect(.addWorkspace, on: &state, effects: [.tabs(.startSession(tabID(4, 1), .direct))]) { state in
            var workspace = Workspace.sample(id: 4, tabs: [1], selected: 1)

            workspace.number = 2

            state.workspaces.append(workspace)
            state.selection = 4
            state.createdCount = 4
        }

        #expect(state.workspaces.map(\.title) == ["Workspace 1", "Workspace 3", "Workspace 2"])
    }

    @Test func addingWorkspaceToAnEmptyWindowStartsTheTitlesOverAtOne() {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.createdCount = 99

        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.id) == [100])
        #expect(state.workspaces.map(\.title) == ["Workspace 1"])
    }

    @Test func addingWorkspaceSkipsTheNumberOfARenamedOne() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .workspace(1, .rename("Build server")))
        workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces.map(\.title) == ["Workspace 1", "Workspace 2"])
    }

    @Test func addingWorkspaceGivesItOneSelectedTabAndStartsItsSession() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(2, 1)])
        #expect(state.workspaces[1].selectedTab == tabID(2, 1))
        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
    }

    // MARK: Closing a workspace

    @Test func closingSelectedWorkspaceSelectsTheOneThatTakesItsPlace() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 2)

        expect(.closing(.runningProcessesChecked(target: .workspace(2), processNames: [])), on: &state) { state in
            state.workspaces.remove(at: 1)
            state.selection = 3
        }
    }

    @Test func closingSelectedLastWorkspaceSelectsTheNewLast() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 3)

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(3), processNames: [])))

        #expect(state.selection == 2)
    }

    @Test func closingUnselectedWorkspaceKeepsTheSelection() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 3)

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])))

        #expect(state.workspaces.map(\.id) == [2, 3])
        #expect(state.selection == 3)
    }

    @Test func closingTheOnlyWorkspaceClearsTheSelection() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])))

        #expect(state.workspaces.isEmpty)
        #expect(state.selection == nil)
    }

    @Test func closingWorkspaceEndsTheSessionsOfItsTabsOnly() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))

        let ended: [WorkspacesEffect] = [.tabs(.endSession(tabID(2, 1))), .tabs(.endSession(tabID(2, 2)))]

        expect(.closing(.runningProcessesChecked(target: .workspace(2), processNames: [])), on: &state, effects: ended) { state in
            state.workspaces.removeLast()
        }
    }

    @Test func closingUnknownWorkspaceChangesNothing() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)
        let before = state

        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(99), processNames: [])))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: selectWorkspace

    @Test func selectingWorkspaceUpdatesTheSelection() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        workspacesReduce(state: &state, action: .selectWorkspace(2))

        #expect(state.selection == 2)
        #expect(state.selectedWorkspace?.id == 2)
    }

    // MARK: Selecting with the keyboard

    @Test func selectingTheNextWorkspaceMovesOneDown() {
        var state = WorkspacesState.sample(ids: [3, 5, 8], selection: 3)

        let effects = workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 5)
        #expect(effects.isEmpty)
    }

    @Test func selectingTheNextWorkspaceAtTheEndWrapsToTheFirst() {
        var state = WorkspacesState.sample(ids: [3, 5, 8], selection: 8)

        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 3)
    }

    @Test func selectingThePreviousWorkspaceMovesOneUp() {
        var state = WorkspacesState.sample(ids: [3, 5, 8], selection: 8)

        workspacesReduce(state: &state, action: .selectPreviousWorkspace)

        #expect(state.selection == 5)
    }

    @Test func selectingThePreviousWorkspaceAtTheStartWrapsToTheLast() {
        var state = WorkspacesState.sample(ids: [3, 5, 8], selection: 3)

        workspacesReduce(state: &state, action: .selectPreviousWorkspace)

        #expect(state.selection == 8)
    }

    @Test func steppingWithoutASelectionStartsAtTheNearEnd() {
        var forward = WorkspacesState.sample(ids: [3, 5, 8], selection: nil)
        var backward = forward

        workspacesReduce(state: &forward, action: .selectNextWorkspace)
        workspacesReduce(state: &backward, action: .selectPreviousWorkspace)

        #expect(forward.selection == 3)
        #expect(backward.selection == 8)
    }

    @Test func steppingWithoutWorkspacesChangesNothing() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state == WorkspacesState())
    }

    // MARK: Sidebar

    @Test func togglingTheSidebarHidesIt() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        let effects = workspacesReduce(state: &state, action: .toggleSidebar)

        #expect(state.isSidebarHidden)
        #expect(effects.isEmpty)
    }

    @Test func togglingAHiddenSidebarShowsIt() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.isSidebarHidden = true

        workspacesReduce(state: &state, action: .toggleSidebar)

        #expect(!state.isSidebarHidden)
    }

    @Test func sidebarHiddenByThePersonGoesIntoTheState() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .setSidebarHidden(true))

        #expect(state.isSidebarHidden)
    }

    // MARK: Commands that name no workspace

    @Test func tabActionWithoutAWorkspaceNamedGoesToTheSelectedOne() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))

        workspacesReduce(state: &state, command: .goToTab(1))

        #expect(state.workspaces[1].selectedTab == tabID(2, 1))
        #expect(state.workspaces[0].selectedTab == tabID(1, 1))
    }

    @Test func tabActionWithoutASelectedWorkspaceDoesNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: nil)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))

        let before = state
        let effects = workspacesReduce(state: &state, command: .lastTab)

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: moveWorkspaces

    @Test func movingWorkspaceBeforeAnotherPutsItInFront() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .moveWorkspaces([3], before: 1))

        #expect(state.workspaces.map(\.id) == [3, 1, 2])
    }

    @Test func movingWorkspaceWithoutTargetPutsItAtTheEnd() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .moveWorkspaces([1], before: nil))

        #expect(state.workspaces.map(\.id) == [2, 3, 1])
    }

    @Test func movingSeveralWorkspacesKeepsTheirRelativeOrder() {
        var state = WorkspacesState.sample(ids: [1, 2, 3, 4], selection: 1)

        workspacesReduce(state: &state, action: .moveWorkspaces([4, 2], before: 1))

        #expect(state.workspaces.map(\.id) == [2, 4, 1, 3])
    }

    @Test func movingWorkspaceKeepsTheSelection() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 2)

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil))

        #expect(state.selection == 2)
    }

    @Test func movingUnknownWorkspaceChangesNothing() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)
        let before = state

        workspacesReduce(state: &state, action: .moveWorkspaces([99], before: 1))

        #expect(state == before)
    }

    // MARK: Renaming a workspace

    @Test func renamingWorkspaceSetsItsNameAndKeepsItsDefaultTitle() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        let effects = workspacesReduce(state: &state, action: .workspace(2, .rename("Build server")))

        #expect(state.workspaces.map { $0.displayName(following: .tab) } == ["Workspace 1", "Build server"])
        #expect(state.workspaces[1].title == "Workspace 2")
        #expect(effects.isEmpty)
    }

    @Test func renamingWorkspaceTrimsSpaceAroundTheName() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .workspace(1, .rename("  Build server \n")))

        #expect(state.workspaces[0].name == "Build server")
    }

    @Test func renamingWorkspaceToNothingRestoresItsDefaultTitle() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .workspace(1, .rename("Build server")))
        workspacesReduce(state: &state, action: .workspace(1, .rename("  ")))

        #expect(state.workspaces[0].name == nil)
        #expect(state.workspaces[0].displayName(following: .tab) == "Workspace 1")
    }

    /// What the sidebar calls the first workspace, with the settings the state has.
    private func displayName(ofFirstWorkspaceIn state: WorkspacesState) -> String {
        state.workspaces[0].displayName(following: state.config.workspaceTitle)
    }

    @Test func renamingWorkspaceToWhatItIsCalledAnywayKeepsThatName() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .workspace(1, .rename("Workspace 1")))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))

        // The name is the person's now, and no longer follows the first tab.
        #expect(state.workspaces[0].name == "Workspace 1")
        #expect(displayName(ofFirstWorkspaceIn: state) == "Workspace 1")
    }

    @Test func renamedWorkspaceKeepsItsNameWhateverItsFirstTabIsCalled() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1, 2], selected: 1)], selection: 1, createdCount: 1)

        workspacesReduce(state: &state, action: .workspace(1, .rename("Build server")))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1), .rename("Deploy")), in: 1))
        workspacesReduce(state: &state, action: .tabs(.moveTabs([tabID(2)], before: tabID(1)), in: 1))

        #expect(displayName(ofFirstWorkspaceIn: state) == "Build server")
    }

    @Test func renamingWorkspaceToNothingGivesItBackTheNameOfItsFirstTab() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1], selected: 1)], selection: 1, createdCount: 1)

        state.workspaces[0].tabs[0].name = "Deploy"

        workspacesReduce(state: &state, action: .workspace(1, .rename("Build server")))
        workspacesReduce(state: &state, action: .workspace(1, .rename("")))

        #expect(state.workspaces[0].name == nil)
        #expect(displayName(ofFirstWorkspaceIn: state) == "Deploy")
    }

    @Test func movingATabToTheFrontRenamesAWorkspaceThatWasNotNamed() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1, 2], selected: 1)], selection: 1, createdCount: 1)

        state.workspaces[0].tabs[0].name = "Deploy"
        state.workspaces[0].tabs[1].name = "Logs"

        #expect(displayName(ofFirstWorkspaceIn: state) == "Deploy")

        workspacesReduce(state: &state, action: .tabs(.moveTabs([tabID(2)], before: tabID(1)), in: 1))

        #expect(displayName(ofFirstWorkspaceIn: state) == "Logs")
    }

    @Test func nameOfAWorkspaceFollowsTheSettingForIt() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1], selected: 1)], selection: 1, createdCount: 1)

        state.workspaces[0].tabs[0].title = "vim"
        state.workspaces[0].tabs[0].directory = "/Users/me/MyProjects/zutto"

        #expect(displayName(ofFirstWorkspaceIn: state) == "vim")
        #expect(state.workspaces[0].automaticName(following: state.config.workspaceTitle) == "vim")

        state.config = Config(values: ["workspace-title": ["directory"]])

        #expect(displayName(ofFirstWorkspaceIn: state) == "zutto")
    }

    @Test func renamingUnknownWorkspaceChangesNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        let before = state

        workspacesReduce(state: &state, action: .workspace(99, .rename("Build server")))

        #expect(state == before)
    }

    @Test func namedWorkspaceKeepsItsNameWhenWorkspacesCloseAndMove() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        workspacesReduce(state: &state, action: .workspace(3, .rename("Build server")))
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])))
        workspacesReduce(state: &state, action: .moveWorkspaces([3], before: 2))

        #expect(state.workspaces.map { $0.displayName(following: .tab) } == ["Build server", "Workspace 2"])
    }

    // MARK: Icon and colour

    @Test func choosingAnIconSetsItOnThatWorkspaceOnly() throws {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)
        let hammer = try #require(WorkspaceIconChoice(symbol: "hammer"))

        expect(.workspace(2, .iconPicked(hammer)), on: &state) {
            $0.workspaces[1].icon = hammer
        }
    }

    @Test func choosingAColorSetsItAndKeepsTheIcon() throws {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0].icon = try #require(WorkspaceIconChoice(symbol: "hammer"))

        expect(.workspace(1, .colorPicked(.purple)), on: &state) {
            $0.workspaces[0].color = .purple
        }
    }

    @Test func choosingTheSidebarsColorTakesTheColorAwayAndKeepsTheIcon() throws {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0].icon = try #require(WorkspaceIconChoice(symbol: "hammer"))
        state.workspaces[0].color = .purple

        expect(.workspace(1, .colorPicked(nil)), on: &state) {
            $0.workspaces[0].color = nil
        }
    }

    @Test func resettingGivesBackTheDefaultIconInTheSidebarsColor() throws {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0].icon = try #require(WorkspaceIconChoice(symbol: "hammer"))
        state.workspaces[0].color = .purple

        expect(.workspace(1, .iconReset), on: &state) {
            $0.workspaces[0].icon = nil
            $0.workspaces[0].color = nil
        }
    }

    @Test func iconOfAnUnknownWorkspaceChangesNothing() throws {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        let hammer = try #require(WorkspaceIconChoice(symbol: "hammer"))

        expect(.workspace(9, .iconPicked(hammer)), on: &state)
        expect(.workspace(9, .colorPicked(.red)), on: &state)
        expect(.workspace(9, .iconReset), on: &state)
    }

    // MARK: focusTerminal

    @Test func focusingTheTerminalTargetsTheSelectedTabOfTheWorkspace() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))

        let effects = workspacesReduce(state: &state, action: .tabs(.focusTerminal, in: 2))

        #expect(effects == [.tabs(.focusTerminal(tabID(2, 2)))])
    }

    @Test func endOfRenamingAWorkspaceGivesTheKeyboardToTheTerminalInFront() {
        var state = WorkspacesState(
            workspaces: [.sample(id: 1, tabs: [1], selected: 1), .sample(id: 2, tabs: [1, 2], selected: 2)],
            selection: 2,
            createdCount: 2
        )

        // The workspace that was renamed is not the one in front.
        expect(.workspace(1, .renameEnded), on: &state, effects: [.tabs(.focusTerminal(tabID(2, 2)))])
    }

    @Test func endOfRenamingWithoutATabInFrontDoesNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        expect(.workspace(1, .renameEnded), on: &state)
    }

    // MARK: tabs

    @Test func tabActionChangesOnlyTheNamedWorkspace() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        let effects = workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))

        #expect(state.workspaces[0].tabs.isEmpty)
        #expect(state.workspaces[1].tabs.count == 1)
        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
    }

    @Test func tabActionForUnknownWorkspaceChangesNothing() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)
        let before = state

        let effects = workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 99))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: The New Tab command

    @Test func newTabInAWorkspaceWithoutTabsIsAddedAtOnce() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        let effects = workspacesReduce(state: &state, command: .newTab)

        #expect(state.workspaces[0].tabs.isEmpty)
        #expect(state.workspaces[1].tabs.count == 1)
        #expect(effects == [.tabs(.startSession(tabID(2, 1), .direct))])
    }

    @Test func newTabAsksWhereTheSelectedTabOfTheSelectedWorkspaceIs() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))

        let effects = workspacesReduce(state: &state, command: .newTab)

        #expect(state.workspaces[1].tabs.count == 1)
        #expect(effects == [.tabs(.checkDirectoryForNewTab(tabID(2, 1)))])
    }

    @Test func newTabWithoutSelectedWorkspaceAddsAWorkspace() {
        var state = WorkspacesState.sample(ids: [1], selection: nil)

        workspacesReduce(state: &state, command: .newTab)

        #expect(state.workspaces.map(\.id) == [1, 2])
        #expect(state.selection == 2)
        #expect(state.workspaces[1].tabs.count == 1)
    }

    // MARK: The Close Tab command

    @Test func closeCommandAsksToCloseTheSelectedTab() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))

        let effects = workspacesReduce(state: &state, command: .closeTab)

        #expect(state.workspaces[0].tabs.count == 2)
        #expect(effects == [.closing(.checkRunningProcesses(.tab(tabID(1, 2)), tabs: [tabID(1, 2)]))])
    }

    @Test func closeCommandQuitsWhenTheWorkspaceHasNoTabs() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        let before = state

        let effects = workspacesReduce(state: &state, command: .closeTab)

        #expect(effects == [.closing(.quit)])
        #expect(state == before)
    }

    @Test func closeCommandInAnEmptyWorkspaceAmongOthersAsksToCloseThatWorkspace() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        expect(command: .closeTab, on: &state, effects: [.closing(.checkRunningProcesses(.workspace(2), tabs: []))])
    }

    @Test func closeCommandInAnEmptyWorkspaceClosesItWhateverTheSetting() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        state.config = Config(values: ["workspace-close-on-last-tab": ["false"]])

        expect(command: .closeTab, on: &state, effects: [.closing(.checkRunningProcesses(.workspace(2), tabs: []))])
    }

    @Test func closeCommandQuitsWhenNoWorkspaceIsSelected() {
        var state = WorkspacesState.sample(ids: [1], selection: nil)

        let effects = workspacesReduce(state: &state, command: .closeTab)

        #expect(effects == [.closing(.quit)])
    }

    // MARK: Asking before closing

    /// Workspace 1 with two tabs, the second selected.
    private func makeStateWithTwoTabs() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))

        return state
    }

    @Test func askingToCloseTabChecksThatTab() {
        var state = makeStateWithTwoTabs()
        let before = state

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .closeRequested), in: 1))

        #expect(state == before)
        #expect(effects == [.closing(.checkRunningProcesses(.tab(tabID(1, 2)), tabs: [tabID(1, 2)]))])
    }

    @Test func askingToCloseWorkspaceChecksAllItsTabs() {
        var state = makeStateWithTwoTabs()
        let before = state

        let effects = workspacesReduce(state: &state, action: .workspace(1, .closeRequested))

        #expect(state == before)
        #expect(effects == [.closing(.checkRunningProcesses(.workspace(1), tabs: [tabID(1, 1), tabID(1, 2)]))])
    }

    @Test func askingToCloseUnknownWorkspaceDoesNothing() {
        var state = makeStateWithTwoTabs()

        let effects = workspacesReduce(state: &state, action: .workspace(99, .closeRequested))

        #expect(effects.isEmpty)
    }

    @Test func askingToCloseTheSelectedWorkspaceChecksAllItsTabs() {
        var state = makeStateWithTwoTabs()

        workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(1, 1)))
        workspacesReduce(state: &state, action: .selectWorkspace(1))

        let effects = workspacesReduce(state: &state, command: .closeWorkspace)

        #expect(state.workspaces.count == 2)
        #expect(effects == [.closing(.checkRunningProcesses(.workspace(1), tabs: [tabID(1, 1), tabID(1, 2)]))])
    }

    @Test func askingToCloseTheSelectedWorkspaceWithoutOneDoesNothing() {
        var state = WorkspacesState.sample(ids: [1], selection: nil)
        let before = state

        let effects = workspacesReduce(state: &state, command: .closeWorkspace)

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    @Test func askingToCloseTheWindowAsksTheAppToQuit() {
        var state = makeStateWithTwoTabs()
        let before = state

        let effects = workspacesReduce(state: &state, action: .closing(.windowCloseRequested))

        #expect(effects == [.closing(.quit)])
        #expect(state == before)
    }

    @Test func windowStaysWhileTheAppIsNotQuitting() {
        var state = makeStateWithTwoTabs()

        expect(.closing(.windowCloseRequested), on: &state, effects: [.closing(.quit)])

        #expect(!state.closing.windowMayClose)
    }

    @Test func windowMayCloseOnceTheAppIsQuittingAndNothingIsAsked() {
        var state = makeStateWithTwoTabs()

        state.closing.isQuitting = true

        expect(.closing(.windowCloseRequested), on: &state)

        #expect(state.closing.windowMayClose)
    }

    @Test func tabWithNothingRunningClosesWithoutAsking() {
        var state = makeStateWithTwoTabs()

        let effects = workspacesReduce(
            state: &state,
            action: .closing(.runningProcessesChecked(target: .tab(tabID(1, 2)), processNames: []))
        )

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(state.closing.confirmation == nil)
        #expect(effects == [.tabs(.endSession(tabID(1, 2)))])
    }

    @Test func workspaceWithNothingRunningClosesWithoutAsking() {
        var state = makeStateWithTwoTabs()

        let effects = workspacesReduce(
            state: &state,
            action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: []))
        )

        #expect(state.workspaces.isEmpty)
        #expect(effects == [.tabs(.endSession(tabID(1, 1))), .tabs(.endSession(tabID(1, 2)))])
    }

    @Test func somethingRunningAsksAndClosesNothing() {
        var state = makeStateWithTwoTabs()

        let effects = workspacesReduce(
            state: &state,
            action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: ["claude", "vim"]))
        )

        let question = CloseConfirmation(target: .workspace(1), processNames: ["claude", "vim"])

        #expect(state.workspaces[0].tabs.count == 2)
        #expect(state.closing.confirmation == question)
        #expect(effects == [.closing(.ask(question))])
    }

    @Test func confirmingClosesTheTabInQuestion() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        let effects = workspacesReduce(state: &state, action: .closing(.confirmed))

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(state.closing.confirmation == nil)
        #expect(effects == [.tabs(.endSession(tabID(1, 1)))])
    }

    @Test func confirmingClosesTheWorkspaceInQuestion() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .workspace(1), processNames: ["claude"])

        let effects = workspacesReduce(state: &state, action: .closing(.confirmed))

        #expect(state.workspaces.isEmpty)
        #expect(state.closing.confirmation == nil)
        #expect(effects == [.tabs(.endSession(tabID(1, 1))), .tabs(.endSession(tabID(1, 2)))])
    }

    @Test func confirmingWithNothingInQuestionDoesNothing() {
        var state = makeStateWithTwoTabs()
        let before = state

        let effects = workspacesReduce(state: &state, action: .closing(.confirmed))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    @Test func cancellingKeepsEverything() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .workspace(1), processNames: ["claude"])

        let effects = workspacesReduce(state: &state, action: .closing(.cancelled))

        #expect(state.workspaces[0].tabs.count == 2)
        #expect(state.closing.confirmation == nil)
        #expect(effects.isEmpty)
    }

    @Test func shellEndingWithdrawsTheQuestionAboutItsTab() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60))), in: 1))

        #expect(state.closing.confirmation == nil)
        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(effects == [.tabs(.endSession(tabID(1, 1))), .closing(.withdrawQuestion)])
    }

    @Test func shellEndingRightAfterItStartedKeepsTheTabAndAQuestionAboutIt() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        expect(
            .tabs(.terminal(tabID(1, 1), .exited(code: 1, ranFor: .milliseconds(50))), in: 1),
            on: &state,
            effects: [.tabs(.showExitMessage(tabID(1, 1), code: 1))]
        )
    }

    @Test func titleFromATerminalKeepsTheQuestionAboutItsTab() {
        var state = makeStateWithTwoTabs()
        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        state.closing.confirmation = question

        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .titleChanged("vim")), in: 1))

        #expect(state.closing.confirmation == question)
    }

    @Test func closingAnotherTabKeepsTheQuestion() {
        var state = makeStateWithTwoTabs()
        let confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        state.closing.confirmation = confirmation

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(1, 2)), processNames: [])))

        #expect(state.closing.confirmation == confirmation)
    }

    @Test func workspaceThatGoesWithItsLastTabWithdrawsTheQuestionAboutIt() {
        var state = makeStateWithTwoWorkspaces()

        state.closing.confirmation = CloseConfirmation(target: .workspace(2), processNames: ["claude"])

        // The shell of its only tab ends while the question about the workspace is open.
        expect(
            .tabs(.terminal(tabID(2, 1), .exited(code: 0, ranFor: .seconds(60))), in: 2),
            on: &state,
            effects: [.tabs(.endSession(tabID(2, 1))), .closing(.withdrawQuestion)]
        ) {
            $0.closing.confirmation = nil
            $0.workspaces.removeLast()
            $0.selection = 1
        }
    }

    // MARK: Closing a workspace with its last tab

    /// Two workspaces with one tab each, the second selected.
    private func makeStateWithTwoWorkspaces(closingWithLastTab: Bool = true) -> WorkspacesState {
        var state = WorkspacesState(
            workspaces: [.sample(id: 1, tabs: [1], selected: 1), .sample(id: 2, tabs: [1], selected: 1)],
            selection: 2,
            createdCount: 2
        )

        state.config = Config(values: ["workspace-close-on-last-tab": [closingWithLastTab ? "true" : "false"]])

        return state
    }

    @Test func closingTheLastTabClosesItsWorkspaceAndSelectsTheNeighbor() {
        var state = makeStateWithTwoWorkspaces()

        expect(.closing(.runningProcessesChecked(target: .tab(tabID(2, 1)), processNames: [])), on: &state, effects: [.tabs(.endSession(tabID(2, 1)))]) {
            $0.workspaces.removeLast()
            $0.selection = 1
        }
    }

    @Test func closingTheLastTabOfAnUnselectedWorkspaceKeepsTheSelection() {
        var state = makeStateWithTwoWorkspaces()

        expect(.closing(.runningProcessesChecked(target: .tab(tabID(1, 1)), processNames: [])), on: &state, effects: [.tabs(.endSession(tabID(1, 1)))]) {
            $0.workspaces.removeFirst()
        }
    }

    @Test func closingTheLastTabWithTheSettingOffKeepsTheWorkspaceEmpty() {
        var state = makeStateWithTwoWorkspaces(closingWithLastTab: false)

        expect(.closing(.runningProcessesChecked(target: .tab(tabID(2, 1)), processNames: [])), on: &state, effects: [.tabs(.endSession(tabID(2, 1)))]) {
            $0.workspaces[1].tabs = []
            $0.workspaces[1].selectedTab = nil
        }
    }

    @Test func closingTheLastTabOfTheOnlyWorkspaceKeepsItEmpty() {
        var state = WorkspacesState(workspaces: [.sample(tabs: [1], selected: 1)], selection: 1, createdCount: 1)

        expect(.closing(.runningProcessesChecked(target: .tab(tabID(1)), processNames: [])), on: &state, effects: [.tabs(.endSession(tabID(1)))]) {
            $0.workspaces[0].tabs = []
            $0.workspaces[0].selectedTab = nil
        }
    }

    @Test func closingATabThatIsNotTheLastKeepsTheWorkspace() {
        var state = makeStateWithTwoWorkspaces()

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 2))
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(2, 2)), processNames: [])))

        #expect(state.workspaces.map(\.id) == [1, 2])
    }

    @Test func shellEndingInTheLastTabClosesItsWorkspace() {
        var state = makeStateWithTwoWorkspaces()

        expect(
            .tabs(.terminal(tabID(2, 1), .exited(code: 0, ranFor: .seconds(60))), in: 2),
            on: &state,
            effects: [.tabs(.endSession(tabID(2, 1)))]
        ) {
            $0.workspaces.removeLast()
            $0.selection = 1
        }
    }

    @Test func shellEndingRightAfterItStartedKeepsTheTabAndItsWorkspace() {
        var state = makeStateWithTwoWorkspaces()

        expect(
            .tabs(.terminal(tabID(2, 1), .exited(code: 1, ranFor: .milliseconds(50))), in: 2),
            on: &state,
            effects: [.tabs(.showExitMessage(tabID(2, 1), code: 1))]
        )
    }

    @Test func idleLastTabClosesWithItsWorkspaceWithoutAQuestion() {
        var state = makeStateWithTwoWorkspaces()

        expect(
            .closing(.runningProcessesChecked(target: .tab(tabID(2, 1)), processNames: [])),
            on: &state,
            effects: [.tabs(.endSession(tabID(2, 1)))]
        ) {
            $0.workspaces.removeLast()
            $0.selection = 1
        }
    }

    @Test func confirmingTheQuestionAboutTheLastTabClosesItsWorkspaceWithoutASecondQuestion() {
        var state = makeStateWithTwoWorkspaces()

        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(2, 1)), processNames: ["claude"])

        expect(.closing(.confirmed), on: &state, effects: [.tabs(.endSession(tabID(2, 1)))]) {
            $0.closing.confirmation = nil
            $0.workspaces.removeLast()
            $0.selection = 1
        }
    }

    @Test func workspaceThatIsAlreadyEmptyIsLeftAloneByItsTabsActions() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        expect(.closing(.runningProcessesChecked(target: .tab(tabID(2, 1)), processNames: [])), on: &state)
        expect(.tabs(.focusTerminal, in: 2), on: &state)
    }

    // MARK: Closing several tabs

    /// Workspace 1 with four tabs, the first selected.
    private func makeStateWithFourTabs() -> WorkspacesState {
        WorkspacesState(workspaces: [.sample(tabs: [1, 2, 3, 4], selected: 1)], selection: 1, createdCount: 1)
    }

    @Test func askingToCloseOtherTabsChecksThemAsOneSet() {
        var state = makeStateWithFourTabs()
        let others = [tabID(1), tabID(3), tabID(4)]

        expect(
            .tabs(.tab(tabID(2), .closeOthersRequested), in: 1),
            on: &state,
            effects: [.closing(.checkRunningProcesses(.tabs(others, keeping: tabID(2)), tabs: others))]
        )
    }

    @Test func closeOtherTabsCommandActsOnTheSelectedTab() {
        var state = makeStateWithFourTabs()
        let others = [tabID(2), tabID(3), tabID(4)]

        expect(
            command: .closeOtherTabs,
            on: &state,
            effects: [.closing(.checkRunningProcesses(.tabs(others, keeping: tabID(1)), tabs: others))]
        )
    }

    @Test func closeTabsToTheRightCommandActsOnTheSelectedTab() {
        var state = makeStateWithFourTabs()

        state.workspaces[0].selectedTab = tabID(3)

        expect(
            command: .closeTabsToTheRight,
            on: &state,
            effects: [.closing(.checkRunningProcesses(.tabs([tabID(4)], keeping: tabID(3)), tabs: [tabID(4)]))]
        )
    }

    @Test func commandsForSeveralTabsDoNothingWithoutASelectedTab() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        expect(command: .closeOtherTabs, on: &state)
        expect(command: .closeTabsToTheRight, on: &state)
    }

    @Test func tabsWithNothingRunningCloseWithoutAskingAndTheSelectedTabThatStaysStaysSelected() {
        var state = makeStateWithFourTabs()
        let toTheRight = [tabID(3), tabID(4)]

        expect(
            .closing(.runningProcessesChecked(target: .tabs(toTheRight, keeping: tabID(2)), processNames: [])),
            on: &state,
            effects: [.tabs(.endSession(tabID(3))), .tabs(.endSession(tabID(4)))]
        ) {
            $0.workspaces[0].tabs.removeLast(2)
        }
    }

    @Test func somethingRunningInTheTabsAsksOnceForAllOfThem() {
        var state = makeStateWithFourTabs()
        let others = [tabID(1), tabID(3), tabID(4)]
        let question = CloseConfirmation(target: .tabs(others, keeping: tabID(2)), processNames: ["claude", "vim"])

        expect(
            .closing(.runningProcessesChecked(target: .tabs(others, keeping: tabID(2)), processNames: ["claude", "vim"])),
            on: &state,
            effects: [.closing(.ask(question))]
        ) {
            $0.closing.confirmation = question
        }
    }

    @Test func confirmingClosesAllTheTabsInQuestion() {
        var state = makeStateWithFourTabs()
        let others = [tabID(1), tabID(3), tabID(4)]

        state.closing.confirmation = CloseConfirmation(target: .tabs(others, keeping: tabID(2)), processNames: ["claude"])

        expect(
            .closing(.confirmed),
            on: &state,
            effects: others.map { .tabs(.endSession($0)) }
        ) {
            $0.closing.confirmation = nil
            $0.workspaces[0].tabs = [WorkspaceTab(id: tabID(2))]
            $0.workspaces[0].selectedTab = tabID(2)
        }
    }

    @Test func cancellingClosesNoneOfTheTabsAndKeepsTheSelection() {
        var state = makeStateWithFourTabs()

        state.closing.confirmation = CloseConfirmation(
            target: .tabs([tabID(3), tabID(4)], keeping: tabID(2)),
            processNames: ["claude"]
        )

        expect(.closing(.cancelled), on: &state) {
            $0.closing.confirmation = nil
        }
    }

    @Test func oneOfTheTabsClosingOnItsOwnLeavesTheQuestionAboutTheOthers() {
        var state = makeStateWithFourTabs()
        let question = CloseConfirmation(target: .tabs([tabID(3), tabID(4)], keeping: tabID(2)), processNames: ["claude"])

        state.closing.confirmation = question

        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(3)), processNames: [])))

        #expect(state.closing.confirmation == question)
    }

    @Test func allOfTheTabsClosingOnTheirOwnWithdrawsTheQuestion() {
        var state = makeStateWithFourTabs()

        state.closing.confirmation = CloseConfirmation(target: .tabs([tabID(4)], keeping: tabID(2)), processNames: ["claude"])

        expect(
            .tabs(.terminal(tabID(4), .exited(code: 0, ranFor: .seconds(60))), in: 1),
            on: &state,
            effects: [.tabs(.endSession(tabID(4))), .closing(.withdrawQuestion)]
        ) {
            $0.closing.confirmation = nil
            $0.workspaces[0].tabs.removeLast()
        }
    }

    @Test func askingToCloseSeveralTabsWhileAQuestionIsOpenIsIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(.tabs(.tab(tabID(1, 2), .closeOthersRequested), in: 1), on: &state)
        expect(.tabs(.tab(tabID(1, 1), .closeToTheRightRequested), in: 1), on: &state)
    }

    // MARK: One question at a time

    /// The state of `makeStateWithTwoTabs` with a second workspace, and a question open
    /// about the first tab of the first.
    private func makeStateWithAnOpenQuestion() -> WorkspacesState {
        var state = makeStateWithTwoTabs()

        workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(1, 1)))

        state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        return state
    }

    @Test func askingToCloseATabWhileAQuestionIsOpenIsIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(.tabs(.tab(tabID(1, 2), .closeRequested), in: 1), on: &state)
    }

    @Test func closeTabCommandWhileAQuestionIsOpenIsIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(command: .closeTab, on: &state)
    }

    @Test func closeTabsCommandsWhileAQuestionIsOpenAreIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(command: .closeOtherTabs, on: &state)
        expect(command: .closeTabsToTheRight, on: &state)
    }

    @Test(arguments: [
        WorkspacesAction.tabs(.tab(tabID(1, 1), .closeRequested), in: 1),
        .tabs(.tab(tabID(1, 1), .closeOthersRequested), in: 1),
        .tabs(.tab(tabID(1, 1), .closeToTheRightRequested), in: 1),
        .workspace(1, .closeRequested),
        .workspace(2, .closeRequested),
        .closing(.windowCloseRequested),
    ])
    func everyRequestToCloseWhileAQuestionIsOpenIsIgnored(action: WorkspacesAction) {
        var state = makeStateWithAnOpenQuestion()

        expect(action, on: &state)
    }

    @Test(arguments: [
        WorkspacesAction.closing(.quitRequested(isSystemShutdown: false)),
        .tabs(.tab(tabID(1, 1), .closeRequested), in: 1),
        .tabs(.tab(tabID(1, 1), .closeOthersRequested), in: 1),
        .tabs(.tab(tabID(1, 1), .closeToTheRightRequested), in: 1),
        .workspace(1, .closeRequested),
        .workspace(2, .closeRequested),
        .closing(.windowCloseRequested),
    ])
    func everyRequestToCloseOrToQuitWithNoQuestionOpenAsksForSomething(action: WorkspacesAction) {
        var state = makeStateWithAnOpenQuestion()

        state.closing.confirmation = nil

        #expect(!workspacesReduce(state: &state, action: action).isEmpty)
    }

    @Test func askingToCloseAWorkspaceWhileAQuestionIsOpenIsIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(.workspace(2, .closeRequested), on: &state)
        expect(command: .closeWorkspace, on: &state)
    }

    @Test func askingToCloseTheWindowWhileAQuestionIsOpenIsIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(.closing(.windowCloseRequested), on: &state)
    }

    @Test func answerAboutWhatIsRunningWhileAQuestionIsOpenIsIgnored() {
        var state = makeStateWithAnOpenQuestion()

        expect(.closing(.runningProcessesChecked(target: .workspace(2), processNames: [])), on: &state)
        expect(.closing(.runningProcessesChecked(target: .workspace(2), processNames: ["vim"])), on: &state)
    }

    // MARK: Quitting

    @Test func requestToQuitChecksEveryTabInTheWindow() {
        var state = makeStateWithTwoTabs()

        workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(1, 1)))

        expect(
            .closing(.quitRequested(isSystemShutdown: false)),
            on: &state,
            effects: [.closing(.checkRunningProcesses(.app, tabs: [tabID(1, 1), tabID(1, 2), tabID(2, 1)]))]
        )
    }

    @Test func appWithNothingRunningQuitsWithoutAskingAndIsToldSo() {
        var state = makeStateWithTwoTabs()

        expect(
            .closing(.runningProcessesChecked(target: .app, processNames: [])),
            on: &state,
            effects: [.closing(.answerQuit(true))]
        ) {
            $0.closing.isQuitting = true
        }
    }

    @Test func appWithSomethingRunningAsksAndAnswersLater() {
        var state = makeStateWithTwoTabs()
        let question = CloseConfirmation(target: .app, processNames: ["claude", "vim"])

        expect(
            .closing(.runningProcessesChecked(target: .app, processNames: ["claude", "vim"])),
            on: &state,
            effects: [.closing(.ask(question))]
        ) {
            $0.closing.confirmation = question
        }
    }

    @Test func confirmingTheQuitQuestionQuitsAndTellsTheApp() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .app, processNames: ["claude"])

        expect(.closing(.confirmed), on: &state, effects: [.closing(.answerQuit(true))]) {
            $0.closing.confirmation = nil
            $0.closing.isQuitting = true
        }
    }

    @Test func cancellingTheQuitQuestionKeepsTheAppAndTellsIt() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .app, processNames: ["claude"])

        expect(.closing(.cancelled), on: &state, effects: [.closing(.answerQuit(false))]) {
            $0.closing.confirmation = nil
        }
    }

    @Test func cancellingAQuestionAboutATabTellsTheAppNothing() {
        var state = makeStateWithAnOpenQuestion()

        expect(.closing(.cancelled), on: &state) {
            $0.closing.confirmation = nil
        }
    }

    @Test func requestToQuitWhileAQuestionAboutSomethingElseIsOpenIsIgnoredAndTheAppCarriesOn() {
        var state = makeStateWithAnOpenQuestion()

        expect(.closing(.quitRequested(isSystemShutdown: false)), on: &state, effects: [.closing(.answerQuit(false))])
    }

    @Test func requestToQuitWhileThePersonIsAskedAboutQuittingWaitsForThatAnswer() {
        var state = makeStateWithTwoTabs()

        state.closing.confirmation = CloseConfirmation(target: .app, processNames: ["claude"])

        expect(.closing(.quitRequested(isSystemShutdown: false)), on: &state)
    }

    @Test func requestToQuitOnceTheAppIsQuittingIsAnsweredYes() {
        var state = makeStateWithTwoTabs()

        state.closing.isQuitting = true

        expect(.closing(.quitRequested(isSystemShutdown: false)), on: &state, effects: [.closing(.answerQuit(true))])
    }

    @Test func answerAboutTheAppThatComesWhileAnotherQuestionIsOpenTellsTheAppToCarryOn() {
        var state = makeStateWithAnOpenQuestion()

        expect(
            .closing(.runningProcessesChecked(target: .app, processNames: [])),
            on: &state,
            effects: [.closing(.answerQuit(false))]
        )
    }

    @Test func systemShutdownQuitsWithoutChecking() {
        var state = makeStateWithTwoTabs()

        expect(.closing(.quitRequested(isSystemShutdown: true)), on: &state, effects: [.closing(.answerQuit(true))]) {
            $0.closing.isQuitting = true
        }
    }

    @Test func systemShutdownTakesAnOpenQuestionOffTheScreen() {
        var state = makeStateWithAnOpenQuestion()

        expect(
            .closing(.quitRequested(isSystemShutdown: true)),
            on: &state,
            effects: [.closing(.withdrawQuestion), .closing(.answerQuit(true))]
        ) {
            $0.closing.confirmation = nil
            $0.closing.isQuitting = true
        }
    }

    @Test func tabsShellEndingLeavesTheQuitQuestionOpen() {
        var state = makeStateWithTwoTabs()
        let question = CloseConfirmation(target: .app, processNames: ["sleep"])

        state.closing.confirmation = question

        workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60))), in: 1))

        #expect(state.closing.confirmation == question)
    }
}
