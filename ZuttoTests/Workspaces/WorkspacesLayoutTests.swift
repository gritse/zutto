//
//  WorkspacesLayoutTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// How the workspaces reducer brings a saved layout back, and when it asks to save one.
struct WorkspacesLayoutTests {
    /// Two workspaces, as a person might have left them: the second one selected, with
    /// its first tab selected, and with numbers missing where something was closed.
    private func makeLayout() -> SavedLayout {
        SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 2,
                    name: "Build server",
                    tabs: [SavedTab(number: 3)],
                    selectedTab: 3,
                    createdTabCount: 3
                ),
                SavedWorkspace(
                    id: 5,
                    tabs: [SavedTab(number: 4, name: "Deploy"), SavedTab(number: 1)],
                    selectedTab: 4,
                    createdTabCount: 6
                ),
            ],
            selection: 5,
            createdCount: 7
        )
    }

    private func allTabs(of state: WorkspacesState) -> [WorkspaceTab.ID] {
        state.allTabs.map(\.id)
    }

    /// The state after `makeLayout()` was brought back.
    private func makeRestoredState() -> WorkspacesState {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        return state
    }

    // MARK: Restoring

    @Test func nothingSavedOpensTheFirstWorkspace() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(nil)))

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.selection == 1)
        #expect(state.layoutPhase == .loaded)

        // With nothing saved it is the first launch, which looks for sessions to import
        // before it has a sheet for them.
        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct)), .claudeImport(.list(ownTabs: [tabID(1, 1)]))])
        #expect(state.claudeImport == ClaudeImport(phase: .probing))
    }

    @Test func firstLaunchDoesNotAskClaudeCodeWhenItsSessionsAreTurnedOff() {
        var state = WorkspacesState()

        state.config = Config(values: ["tab-restore-claude-code-session": ["false"]])

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(nil)))

        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
        #expect(state.claudeImport == nil)
    }

    @Test func savedLayoutWithoutWorkspacesIsNotAFirstLaunch() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout())))

        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
    }

    @Test func savedWorkspacesComeBackInOrderWithTheirNames() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.workspaces.map(\.id) == [2, 5])
        #expect(state.workspaces.map(\.name) == ["Build server", nil])
        #expect(state.workspaces.map { $0.displayName(following: .tab) } == ["Build server", "Deploy"])
    }

    @Test func savedTabsComeBackInOrderWithTheirNames() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(5, 4), tabID(5, 1)])
        #expect(state.workspaces[1].tabs.map(\.name) == ["Deploy", nil])
    }

    @Test func savedSelectionsComeBack() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.selection == 5)
        #expect(state.workspaces.map(\.selectedTab) == [tabID(2, 3), tabID(5, 4)])
    }

    @Test func everyRestoredTabGetsAFreshShell() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(effects == [
            .tabs(.startSession(tabID(2, 3), .direct)),
            .tabs(.startSession(tabID(5, 4), .direct)),
            .tabs(.startSession(tabID(5, 1), .direct)),
        ])
    }

    @Test func savedCountersComeBack() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.createdCount == 7)
        #expect(state.workspaces.map(\.createdTabCount) == [3, 6])
    }

    @Test func newWorkspaceAfterRestoringNeverReusesANumber() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(5, 4)))

        #expect(state.workspaces.map(\.id) == [2, 5, 8])
    }

    @Test func newTabAfterRestoringNeverReusesANumber() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 5))

        #expect(state.workspaces[1].tabs.map(\.id.number) == [4, 1, 7])
    }

    @Test func counterBehindAnIdInUseIsRaisedToIt() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.createdCount = 1
        layout.workspaces[1].createdTabCount = 0

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.createdCount == 5)
        #expect(state.workspaces[1].createdTabCount == 4)
    }

    @Test func workspaceNumberedApartFromItsIdKeepsItsNumber() {
        var state = WorkspacesState.sample(ids: [7], selection: 7)

        state.workspaces[0].number = 2

        #expect(state.layout.workspaces.map(\.number) == [2])

        let layout = state.layout

        state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces.map(\.title) == ["Workspace 2"])
    }

    @Test func workspaceSavedWithoutANumberIsNumberedAfterItsId() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.workspaces.map(\.number) == [2, 5])
    }

    @Test func newWorkspaceAfterRestoringTakesTheLowestFreeNumber() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(5, 4)))

        #expect(state.workspaces.map(\.title) == ["Workspace 2", "Workspace 5", "Workspace 1"])
    }

    @Test func selectionThatPointsAtNothingMovesToTheFirst() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.selection = 99
        layout.workspaces[1].selectedTab = nil

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.selection == 2)
        #expect(state.workspaces[1].selectedTab == tabID(5, 4))
    }

    @Test func savedLayoutWithoutWorkspacesOpensOneWithTheNextNumber() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(SavedLayout(createdCount: 3))))

        #expect(state.workspaces.map(\.id) == [4])
        #expect(state.selection == 4)
    }

    @Test func layoutIsBroughtBackOnlyOnce() {
        var state = makeRestoredState()
        let before = state

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(nil)))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    @Test func failedLoadOpensTheFirstWorkspaceAndRecordsTheFailure() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.loadFailed(message: "damaged")))

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.layoutPhase == .failed(message: "damaged"))
        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
    }

    @Test func restoringTheLayoutOfAStateGivesTheSameLayout() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.layout == makeLayout())
    }

    // MARK: Saving

    @Test(arguments: [
        WorkspacesAction.newWorkspaceDirectoryChecked(nil, of: tabID(5, 4)),
        .closing(.runningProcessesChecked(target: .workspace(2), processNames: [])),
        .selectWorkspace(2),
        .moveWorkspaces([5], before: 2),
        .workspace(5, .rename("Notes")),
        .selectPreviousWorkspace,
        .toggleSidebar,
        .setSidebarHidden(true),
        .machine(.thisMac, .setExpanded(false)),
        .tabs(.selectNextTab, in: 5),
        .tabs(.newTabDirectoryChecked(nil), in: 2),
        .tabs(.newTabDirectoryChecked("/tmp"), in: 5),
        .closing(.runningProcessesChecked(target: .tab(WorkspaceTab.ID(workspace: 5, number: 1)), processNames: [])),
        .tabs(.tab(WorkspaceTab.ID(workspace: 5, number: 1), .select), in: 5),
        .tabs(
            .moveTabs([WorkspaceTab.ID(workspace: 5, number: 1)], before: WorkspaceTab.ID(workspace: 5, number: 4)),
            in: 5
        ),
        .tabs(.tab(WorkspaceTab.ID(workspace: 5, number: 1), .rename("Logs")), in: 5),
    ])
    func changeToTheLayoutStartsASave(action: WorkspacesAction) {
        var state = makeRestoredState()
        let before = state.layout

        let effects = workspacesReduce(state: &state, action: action)

        #expect(state.layout != before)
        #expect(effects.last == .layout(.scheduleSave))
    }

    @Test(arguments: [
        WorkspacesAction.tabs(.terminal(WorkspaceTab.ID(workspace: 5, number: 1), .titleChanged("vim")), in: 5),
        .selectWorkspace(5),
        .setSidebarHidden(false),
        .machine(.thisMac, .setExpanded(true)),
        .tabs(.goToTab(1), in: 5),
        .tabs(.clearScreen, in: 5),
        .tabs(.newTab, in: 5),
        .config(.loaded(Config())),
        .tabs(.focusTerminal, in: 5),
        .workspace(2, .closeRequested),
        .closing(.runningProcessesChecked(target: .workspace(2), processNames: ["claude"])),
    ])
    func whatLeavesTheLayoutAloneStartsNoSave(action: WorkspacesAction) {
        var state = makeRestoredState()
        let before = state.layout

        let effects = workspacesReduce(state: &state, action: action)

        #expect(state.layout == before)
        #expect(!effects.contains(.layout(.save(before))))
        #expect(!effects.contains(.layout(.scheduleSave)))
    }

    @Test func changeStartsOneSaveEvenWhenItTakesSeveralSteps() {
        var state = makeRestoredState()

        // Adding a workspace also adds its first tab.
        let effects = workspacesReduce(state: &state, action: .newWorkspaceDirectoryChecked(nil, of: tabID(5, 4)))

        #expect(effects == [.tabs(.startSession(tabID(8, 1), .direct)), .layout(.scheduleSave)])
    }

    /// With no workspace selected, the new one is made at once, on this Mac.
    @Test func nothingIsSavedBeforeTheLayoutIsBroughtBack() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .addWorkspace)

        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
    }

    @Test func bringingTheLayoutBackDoesNotSaveIt() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(!effects.contains(.layout(.save(state.layout))))
    }

    @Test func saveThatIsDueAsksWhereEveryShellIs() {
        var state = makeRestoredState()

        expect(.layout(.saveDue), on: &state, effects: [.layout(.checkDirectories(allTabs(of: state)))])
    }

    @Test(arguments: [LayoutPhase.idle, .off, .suspended(message: "newer"), .closing, .closed])
    func saveThatIsDueWhileNothingIsSavedDoesNothing(phase: LayoutPhase) {
        var state = makeRestoredState()

        state.layoutPhase = phase

        expect(.layout(.saveDue), on: &state)
    }

    @Test func quittingDropsTheWaitingSaveAndAsksWhereEveryShellIsForOneLastSave() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(state.layoutPhase == .closing)
        #expect(effects == [.layout(.cancelSave), .layout(.checkDirectories(allTabs(of: state))), .remotes(.disconnectAll)])
    }

    @Test func quittingBeforeTheLayoutWasBroughtBackSavesNothing() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(state.layoutPhase == .closed)
        #expect(effects == [.remotes(.disconnectAll)])
    }

    @Test func tabClosingWhileTheAppQuitsIsNotSaved() {
        var state = makeRestoredState()

        state.layoutPhase = .closed

        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(5, 1)), processNames: [])))

        #expect(effects == [.tabs(.endSession(tabID(5, 1)))])
    }

    @Test func failedSaveIsRecorded() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .layout(.saveFailed(message: "disk full")))

        #expect(state.layoutPhase == .failed(message: "disk full"))
        #expect(effects.isEmpty)
    }

    @Test func changesAreStillSavedAfterAFailure() {
        var state = makeRestoredState()

        state.layoutPhase = .failed(message: "disk full")

        let effects = workspacesReduce(state: &state, action: .workspace(5, .rename("Notes")))

        #expect(effects == [.layout(.scheduleSave)])
    }

    @Test func failedSaveWhileTheAppQuitsChangesNothing() {
        var state = makeRestoredState()

        state.layoutPhase = .closed

        workspacesReduce(state: &state, action: .layout(.saveFailed(message: "disk full")))

        #expect(state.layoutPhase == .closed)
    }

    // MARK: A layout that must be left alone

    @Test func layoutLeftAloneOpensTheFirstWorkspaceAndStopsTheSaving() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.leftAlone(message: "newer")))

        #expect(state.workspaces.map(\.id) == [1])
        #expect(state.layoutPhase == .suspended(message: "newer"))
        #expect(effects == [.tabs(.startSession(tabID(1, 1), .direct))])
    }

    @Test func changeIsNotSavedWhileTheLayoutIsLeftAlone() {
        var state = makeRestoredState()

        state.layoutPhase = .suspended(message: "newer")

        let effects = workspacesReduce(state: &state, action: .workspace(5, .rename("Notes")))

        #expect(effects.isEmpty)
    }

    @Test func quittingWhileTheLayoutIsLeftAloneSavesNothing() {
        var state = makeRestoredState()

        state.layoutPhase = .suspended(message: "newer")

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(state.layoutPhase == .closed)
        #expect(effects == [.remotes(.disconnectAll)])
    }

    @Test func readingTheConfigAgainDoesNotStartSavingOverALayoutLeftAlone() {
        var state = makeRestoredState()

        state.layoutPhase = .suspended(message: "newer")

        workspacesReduce(state: &state, action: .config(.loaded(Config())))

        #expect(state.layoutPhase == .suspended(message: "newer"))
    }

    // MARK: After a failed save

    @Test func saveThatWorksEndsAFailure() {
        var state = makeRestoredState()

        state.layoutPhase = .failed(message: "disk full")

        let effects = workspacesReduce(state: &state, action: .layout(.saved))

        #expect(state.layoutPhase == .loaded)
        #expect(effects.isEmpty)
    }

    @Test(arguments: [LayoutPhase.loaded, .off, .suspended(message: "newer"), .closing, .closed])
    func saveThatWorksChangesNoOtherPhase(phase: LayoutPhase) {
        var state = makeRestoredState()

        state.layoutPhase = phase

        workspacesReduce(state: &state, action: .layout(.saved))

        #expect(state.layoutPhase == phase)
    }

    // MARK: Moved tabs

    @Test func movedTabIsSavedInItsNewWorkspace() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(5, 4)])))

        #expect(state.layout.workspaces[0].tabs == [SavedTab(number: 3), SavedTab(number: 4, name: "Deploy")])
        #expect(state.layout.workspaces[0].selectedTab == 3)
        #expect(state.layout.workspaces[0].createdTabCount == 4)
        #expect(state.layout.workspaces[1].tabs == [SavedTab(number: 1)])
        #expect(state.layout.workspaces[1].selectedTab == 1)
    }

    @Test func movedTabComesBackInItsNewWorkspaceAfterARelaunch() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(5, 4)])))

        var relaunched = WorkspacesState()

        workspacesReduce(state: &relaunched, action: .layout(.loaded(state.layout)))

        #expect(relaunched.workspaces[0].tabs.map(\.id) == [tabID(2, 3), tabID(2, 4)])
        #expect(relaunched.workspaces[0].tabs[1].name == "Deploy")
        #expect(relaunched.layout == state.layout)
    }

    // MARK: Sidebar

    @Test func hiddenSidebarIsSavedAndAShownOneIsLeftOut() {
        var state = makeRestoredState()

        #expect(state.layout.isSidebarHidden == nil)

        state.isSidebarHidden = true

        #expect(state.layout.isSidebarHidden == true)
    }

    @Test func hiddenSidebarComesBackHidden() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.isSidebarHidden = true

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.isSidebarHidden)
        #expect(state.layout == layout)
    }

    @Test func layoutSavedBeforeTheSidebarWasKeptComesBackWithItShowing() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(!state.isSidebarHidden)
    }

    @Test func collapsedGroupsAreSavedInOneOrderAndLeftOutWithoutOne() {
        var state = makeRestoredState()

        #expect(state.layout.isThisMacCollapsed == nil)
        #expect(state.layout.collapsedMachines == nil)

        state.collapsedSections = [.machine("Playground"), .thisMac, .machine("Attic")]

        #expect(state.layout.isThisMacCollapsed == true)
        #expect(state.layout.collapsedMachines == ["Attic", "Playground"])
    }

    /// The selected workspace is in one of them, which stays collapsed: the launch
    /// brings back what the person left.
    @Test func collapsedGroupsComeBackCollapsed() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.isThisMacCollapsed = true
        layout.collapsedMachines = ["Playground"]

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.selectedWorkspace?.machine == nil)
        #expect(state.collapsedSections == [.thisMac, .machine("Playground")])
        #expect(state.layout == layout)
    }

    @Test func layoutSavedBeforeAGroupCouldBeCollapsedComesBackWithEveryGroupExpanded() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(state.collapsedSections.isEmpty)
    }

    // MARK: Directories

    @Test func savedDirectoriesComeBack() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[1].tabs[0].directory = "/Users/me/src"

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces[1].tabs.map(\.directory) == ["/Users/me/src", nil])
        #expect(state.directory(of: tabID(5, 4)) == "/Users/me/src")
    }

    @Test func checkedDirectoriesGoIntoTheStateAndAreSaved() {
        var state = makeRestoredState()

        let effects = workspacesReduce(
            state: &state,
            action: .layout(.directoriesChecked([tabID(2, 3): "/tmp", tabID(5, 1): "/Users/me/src"]))
        )

        #expect(state.directory(of: tabID(2, 3)) == "/tmp")
        #expect(state.directory(of: tabID(5, 1)) == "/Users/me/src")
        #expect(state.layout.workspaces[1].tabs.map(\.directory) == [nil, "/Users/me/src"])
        #expect(effects == [.layout(.save(state.layout))])
    }

    @Test func tabWhoseShellCouldNotTellKeepsItsDirectory() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[0].tabs[0].directory = "/Users/me/src"
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        workspacesReduce(state: &state, action: .layout(.directoriesChecked([tabID(5, 4): "/tmp"])))

        #expect(state.directory(of: tabID(2, 3)) == "/Users/me/src")
    }

    @Test func checkedDirectoriesAreSavedEvenWhenNoneChanged() {
        var state = makeRestoredState()

        // The check was asked for because something else in the layout changed.
        let effects = workspacesReduce(state: &state, action: .layout(.directoriesChecked([:])))

        #expect(effects == [.layout(.save(state.layout))])
    }

    @Test func lastCheckWhileQuittingIsSavedAndEndsTheSaving() {
        var state = makeRestoredState()

        state.layoutPhase = .closing

        let effects = workspacesReduce(state: &state, action: .layout(.directoriesChecked([tabID(2, 3): "/tmp"])))

        #expect(state.layoutPhase == .closed)
        #expect(effects == [.layout(.save(state.layout))])
        #expect(state.layout.workspaces[0].tabs[0].directory == "/tmp")
    }

    @Test(arguments: [LayoutPhase.idle, .closed])
    func checkedDirectoriesAreIgnoredOutsideSaving(phase: LayoutPhase) {
        var state = makeRestoredState()

        state.layoutPhase = phase

        let before = state
        let effects = workspacesReduce(state: &state, action: .layout(.directoriesChecked([tabID(2, 3): "/tmp"])))

        #expect(state == before)
        #expect(effects.isEmpty)
    }

    // MARK: Icon and colour

    @Test func iconAndColorComeBackWithTheWorkspace() {
        var layout = makeLayout()

        layout.workspaces[0].icon = "hammer"
        layout.workspaces[0].color = "orange"

        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces.map(\.icon?.symbol) == ["hammer", nil])
        #expect(state.workspaces.map(\.color) == [.orange, nil])
        #expect(state.layout == layout)
    }

    @Test func iconOrColorThisVersionDoesNotHaveComesBackAsTheDefault() {
        var layout = makeLayout()

        layout.workspaces[0].icon = "no.such.symbol"
        layout.workspaces[0].color = "ultraviolet"

        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces[0].icon == nil)
        #expect(state.workspaces[0].color == nil)
    }

    @Test(arguments: [
        WorkspacesAction.workspace(5, .colorPicked(.red)),
        .workspace(2, .iconReset),
    ])
    func changeToAnIconOrColorSchedulesASave(action: WorkspacesAction) {
        var state = makeRestoredState()

        state.workspaces[0].color = .blue

        let effects = workspacesReduce(state: &state, action: action)

        #expect(effects == [.layout(.scheduleSave)])
    }

    @Test func choosingAnIconSchedulesASave() throws {
        var state = makeRestoredState()
        let hammer = try #require(WorkspaceIconChoice(symbol: "hammer"))

        let effects = workspacesReduce(state: &state, action: .workspace(5, .iconPicked(hammer)))

        #expect(effects == [.layout(.scheduleSave)])
    }

    // MARK: Workspaces on other machines

    private static let session = SessionID(build: .debug, uuid: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!)

    /// A window with a workspace on this Mac and one on the playground, whose first
    /// tab has a session and whose second has none yet.
    private func makeStateWithAMachine() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 2)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)
        state.workspaces[1] = .sample(id: 2, tabs: [1, 2], selected: 1, machine: "Playground")
        state.workspaces[1].tabs[0].relay = TabRelay(session: Self.session)
        state.remotes.machines = [.sample(name: "Playground")]

        return state
    }

    /// The machine is kept by its name, with the workspace and with each session,
    /// and never by where it is reached.
    @Test func workspaceOnAMachineIsSavedWithTheMachinesNameAndNothingOfThisMacs() {
        var state = makeStateWithAMachine()

        // What a tab on a machine must never hold, kept out of the file all the same.
        state.workspaces[1].tabs[0].directory = "/Users/me"
        state.workspaces[1].tabs[0].claudeSession = ClaudeSession(id: "abc")
        state.config = Config(values: ["tab-restore-claude-code-session": ["true"]])

        let saved = state.layout.workspaces[1]

        #expect(saved.machine == "Playground")
        #expect(saved.tabs[0].session == SavedSession(id: Self.session.uuid.uuidString, folder: "zutto-debug", machine: "Playground"))
        #expect(saved.tabs[0].directory == nil)
        #expect(saved.tabs[0].claude == nil)
        #expect(saved.tabs[1].session == nil)
        #expect(state.layout.workspaces[0].machine == nil)
    }

    /// A file an older Zutto reads must not hold a workspace it would bring back on
    /// this Mac: with one on a machine the layout is of a version that Zutto leaves
    /// alone, and without one it is the version it always was.
    @Test func layoutWithAWorkspaceOnAMachineIsVersionTwoAndAnyOtherIsVersionOne() {
        var state = makeStateWithAMachine()

        #expect(state.layout.version == 2)
        #expect(SavedLayout.versionWithMachines == 2)

        state.workspaces.removeLast()

        #expect(state.layout.version == 1)
        #expect(WorkspacesState().layout.version == 1)
    }

    /// A machine's workspaces are its agent's catalog's: one the layout kept of a
    /// machine is of a version before that, and is gone at the next launch, without
    /// a word; this Mac's and how the window showed the catalogs stay.
    @Test func workspaceOfAMachineThatTheLayoutKeptIsDroppedWhenItComesBack() {
        let state = makeStateWithAMachine()
        var layout = state.layout
        var restored = WorkspacesState()

        layout.catalogs = [SavedCatalogView(machine: "Playground", selection: "W")]
        restored.remotes = state.remotes
        workspacesReduce(state: &restored, action: .layout(.loaded(layout)))

        #expect(restored.workspaces.map(\.machine) == [nil])
        #expect(restored.workspaces.map(\.id) == [1])
        #expect(restored.setAside.isEmpty)
        #expect(restored.savedCatalogViews == layout.catalogs)
        #expect(restored.layout.workspaces.map(\.machine) == [nil])
    }

    @Test func layoutWithoutMachinesWorkspacesKeepsThisMacsAlone() {
        let layout = makeStateWithAMachine().layout.withoutMachinesWorkspaces()

        #expect(layout.workspaces.map(\.id) == [1])
    }

    /// Tabs on a machine are behind the relay whatever the settings say, and come
    /// back with no directory and no Claude Code session, also from a file that was
    /// changed by hand to hold them.
    @Test func tabOnAMachineComesBackWithNothingOfThisMacsWhateverTheFileHolds() {
        let saved = SavedWorkspace(
            id: 2,
            machine: "Playground",
            tabs: [SavedTab(number: 1, directory: "/Users/me", claude: SavedClaudeSession(id: "abc"))],
            selectedTab: 1,
            createdTabCount: 1
        )

        let workspace = Workspace(saved: saved, withDirectories: true, withClaudeSessions: true)

        #expect(workspace.machine == "Playground")
        #expect(workspace.tabs == [WorkspaceTab(id: tabID(2, 1), relay: TabRelay())])
    }

    /// A session is its workspace's machine's. One that was saved for another
    /// machine, or for none, would be looked for where it never ran, found gone,
    /// and a second one started: it is dropped, and the tab gets a new session.
    @Test(arguments: ["Attic", nil])
    func sessionSavedForAnotherMachineThanItsWorkspacesIsDropped(machine: String?) {
        var session = Self.session.saved

        session.machine = machine

        let saved = SavedWorkspace(id: 2, machine: "Playground", tabs: [SavedTab(number: 1, session: session)], createdTabCount: 1)
        let workspace = Workspace(saved: saved)

        #expect(workspace.tabs[0].relay == TabRelay())
    }

    /// A workspace on this Mac does not take a session that was saved for a machine.
    @Test func sessionSavedForAMachineIsNotTakenByAWorkspaceOnThisMac() {
        var session = Self.session.saved

        session.machine = "Playground"

        let saved = SavedWorkspace(id: 1, tabs: [SavedTab(number: 1, session: session)], createdTabCount: 1)

        #expect(Workspace(saved: saved).tabs[0].relay == nil)
    }

    /// What the person had seen of a program is kept with a session on a machine too.
    @Test func whatThePersonHadSeenIsKeptWithASessionOnAMachine() {
        var state = makeStateWithAMachine()

        state.workspaces[1].tabs[0].status = ProgramStatus(program: "make", activity: .done)
        state.workspaces[1].tabs[0].outcomeWasSeen = true

        #expect(state.layout.workspaces[1].tabs[0].session?.seen == "done")
        #expect(state.layout.workspaces[1].tabs[0].session?.machine == "Playground")
    }
}
