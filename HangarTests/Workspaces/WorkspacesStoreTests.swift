//
//  WorkspacesStoreTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// The store carries out the effects the reducer returns. These tests run it against
/// fakes, so no shell is started and no file is read.
@MainActor
struct WorkspacesStoreTests {
    private let sessions = FakeTerminalSessions()
    private let layouts = InMemoryLayoutStore()
    private let layoutSaves = FakeLayoutSaveSchedule()
    private let sounds = FakeSoundPlayer()
    private let questions = FakeCloseQuestions()
    private let ghostty = FakeGhosttyConfigImporter()
    private let config = Config(values: ["font-size": ["18"]])
    private let store: WorkspacesStore

    init() {
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: config),
            layoutStore: layouts,
            layoutSaves: layoutSaves,
            sounds: sounds,
            closeQuestions: questions,
            ghosttyImporter: ghostty,
            claudeSessions: FakeClaudeSessionListing()
        )
    }

    // MARK: Attention

    @Test func tabInTheBackgroundThatAsksForAttentionIsHeard() {
        store.send(.windowAppeared)
        store.send(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played == [.bundled("attention-needs-input")])
    }

    @Test func tabInFrontWhoseProgramFinishesIsNotHeard() {
        store.send(.windowAppeared)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.done)))

        #expect(sounds.played.isEmpty)
    }

    @Test func tabInFrontWhoseProgramNeedsInputIsHeard() {
        store.send(.windowAppeared)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played == [.bundled("attention-needs-input")])
    }

    @Test func tabThatAsksAgainRightAwayIsHeardOnce() {
        store.send(.windowAppeared)
        store.send(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.working)))
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played == [.bundled("attention-needs-input")])
        #expect(store.state.workspaces[0].tabs[0].attention == .needsInput)
    }

    @Test func twoTabsThatAskRightAfterEachOtherAreBothHeard() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))
        sessions.onEvent(tabID(1, 2), .programStatusChanged(.claudeCode(.done)))

        #expect(sounds.played == [.bundled("attention-needs-input"), .bundled("attention-finished")])
    }

    @Test func soundThatCannotBeFoundLeavesTheMarkAndPlaysNothing() {
        sounds.missing = [.bundled("attention-needs-input")]

        store.send(.windowAppeared)
        store.send(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played.isEmpty)
        #expect(store.state.workspaces[0].tabs[0].attention == .needsInput)
    }

    // MARK: Sessions

    @Test func creatingStoreStartsNothing() {
        #expect(store.state.workspaces.isEmpty)
        #expect(sessions.running.isEmpty)
    }

    @Test func windowAppearingStartsTheSessionOfTheFirstTab() {
        store.send(.windowAppeared)

        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func addingTabStartsItsSession() {
        store.send(.windowAppeared)
        store.send(.newTab)

        #expect(sessions.running == [tabID(1, 1), tabID(1, 2)])
    }

    @Test func closingTabEndsItsSession() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.tabs(.closeTab(tabID(1, 1)), in: 1))

        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func closingWorkspaceEndsTheSessionsOfItsTabs() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        store.send(.closeWorkspace(1))

        #expect(sessions.running == [tabID(2, 1)])
    }

    @Test func openingAndClosingAsksTheTerminalsForExactlyThis() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        store.send(.closeWorkspace(1))

        // The whole list: nothing else was started, ended, focused or cleared.
        #expect(sessions.calls == [
            .start(tabID(1, 1), directory: nil),
            .start(tabID(1, 2), directory: nil),
            .start(tabID(2, 1), directory: nil),
            .end(tabID(1, 1)),
            .end(tabID(1, 2)),
        ])
    }

    @Test func shellThatEndsRightAfterItStartsKeepsItsTabAndShowsAMessage() {
        store.send(.windowAppeared)

        // What the terminal reports when its shell dies at startup.
        sessions.onEvent(tabID(1, 1), .exited(code: 127, ranFor: .milliseconds(30)))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(sessions.calls == [
            .start(tabID(1, 1), directory: nil),
            .showExitMessage(tabID(1, 1), code: 127),
        ])
    }

    @Test func layoutStoreIsAskedForExactlyThis() {
        store.send(.windowAppeared)
        store.send(.workspace(1, .rename("Notes")))

        #expect(layouts.calls == [.load, .save(store.state.layout)])
    }

    @Test func shellExitingClosesItsTab() {
        store.send(.windowAppeared)
        store.send(.newTab)

        // What the terminal reports when its shell exits.
        sessions.onEvent(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func terminalTitleBecomesTheTabTitle() {
        store.send(.windowAppeared)

        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        #expect(store.state.workspaces[0].tabs[0].title == "vim")
    }

    @Test func appearanceChangeLoadsTheConfigAndAppliesItToTheTerminals() {
        store.send(.appearanceChanged(isDark: true))

        #expect(store.state.config == config)
        #expect(sessions.appliedConfigs == [config])
    }

    @Test func closeCommandWithoutTabsQuits() {
        var quit = false

        store.quit = { quit = true }
        store.send(.requestCloseFrontmost)

        #expect(quit)
    }

    @Test func closeTabCommandInAnEmptyWorkspaceAmongOthersClosesThatWorkspace() {
        var quit = false

        store.quit = { quit = true }
        store.send(.configLoaded(Config(values: ["workspace-close-on-last-tab": ["false"]])))
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        store.send(.tabs(.closeTab(tabID(2, 1)), in: 2))

        // What ⌘W sends.
        store.send(AppCommand.closeTab.action)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(!quit)
    }

    @Test func exitInTheLastTabClosesItsWorkspace() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        sessions.onEvent(tabID(2, 1), .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(store.state.selection == 1)
        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func closeTabCommandOnABusyLastTabAsksOnceAndClosesTheWorkspaceWithIt() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(2, 1)] = "claude"

        store.send(AppCommand.closeTab.action)
        questions.answer(true)

        #expect(questions.calls == [.ask(CloseConfirmation(target: .tab(tabID(2, 1)), processNames: ["claude"]))])
        #expect(store.state.workspaces.map(\.id) == [1])
    }

    // MARK: Asking before closing

    @Test func askingToCloseAnIdleTabClosesIt() {
        store.send(.windowAppeared)
        store.send(.newTab)

        store.send(.tabs(.requestCloseTab(tabID(1, 2)), in: 1))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closeConfirmation == nil)
        #expect(questions.calls.isEmpty)
    }

    @Test func askingToCloseABusyTabAsksFirst() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        #expect(store.state.workspaces[0].tabs.count == 1)
        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closeConfirmation == question)
        #expect(questions.calls == [.ask(question)])
    }

    @Test func commandWOnABusyTabAsksFirst() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.requestCloseFrontmost)

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(store.state.closeConfirmation?.target == .tab(tabID(1, 1)))
    }

    @Test func askingToCloseAnIdleWorkspaceClosesIt() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        store.send(.workspace(1, .closeRequested))

        #expect(store.state.workspaces.map(\.id) == [2])
        #expect(sessions.running == [tabID(2, 1)])
    }

    @Test func askingToCloseABusyWorkspaceNamesOnlyItsOwnProcesses() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 2)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        store.send(.workspace(1, .closeRequested))

        #expect(store.state.workspaces.count == 2)
        #expect(store.state.closeConfirmation == CloseConfirmation(target: .workspace(1), processNames: ["claude"]))
    }

    @Test func closeWorkspaceCommandClosesTheSelectedIdleWorkspace() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        // What ⌥⌘W sends.
        store.send(AppCommand.closeWorkspace.action)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func closeWorkspaceCommandAsksFirstWhenSomethingIsRunning() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(2, 1)] = "claude"

        store.send(AppCommand.closeWorkspace.action)

        #expect(store.state.workspaces.count == 2)
        #expect(store.state.closeConfirmation == CloseConfirmation(target: .workspace(2), processNames: ["claude"]))
    }

    @Test func askingToCloseTheWindowAsksTheAppToQuit() {
        var quit = false

        store.quit = { quit = true }
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.requestCloseWindow)

        // The question follows when the app passes the request back as `quitRequested`.
        #expect(quit)
        #expect(store.state.closeConfirmation == nil)
    }

    @Test func confirmingClosesTheBusyTabAndEndsItsSession() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        questions.answer(true)

        #expect(store.state.workspaces[0].tabs.isEmpty)
        #expect(sessions.running.isEmpty)
        #expect(store.state.closeConfirmation == nil)
    }

    @Test func answeringNoKeepsEverything() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        questions.answer(false)

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closeConfirmation == nil)
    }

    @Test func secondCloseRequestWhileAQuestionIsOpenAsksNothingAndClosesNothing() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        // ⌘W on the idle tab of workspace 2, ⌥⌘W and ⇧⌘W.
        store.send(AppCommand.closeTab.action)
        store.send(AppCommand.closeWorkspace.action)
        store.send(AppCommand.closeWindow.action)

        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        #expect(questions.calls == [.ask(question)])
        #expect(store.state.closeConfirmation == question)
        #expect(sessions.running == [tabID(1, 1), tabID(1, 2), tabID(2, 1)])
    }

    @Test func tabThatClosesOnItsOwnTakesItsQuestionOffTheScreen() {
        store.send(.windowAppeared)
        store.send(.newTab)
        sessions.runningProcesses[tabID(1, 1)] = "sleep"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        sessions.onEvent(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60)))

        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["sleep"])

        #expect(questions.calls == [.ask(question), .withdraw])
        #expect(store.state.closeConfirmation == nil)
    }

    @Test func closingOtherTabsAsksOnceNamingWhatRunsInAllOfThem() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.newTab)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        sessions.runningProcesses[tabID(1, 2)] = "vim"
        sessions.runningProcesses[tabID(1, 3)] = "top"

        store.send(.tabs(.requestCloseOtherTabs(tabID(1, 2)), in: 1))

        let others = [tabID(1, 1), tabID(1, 3)]

        #expect(questions.calls == [
            .ask(CloseConfirmation(target: .tabs(others, keeping: tabID(1, 2)), processNames: ["claude", "top"])),
        ])
        #expect(sessions.running == [tabID(1, 1), tabID(1, 2), tabID(1, 3)])

        questions.answer(true)

        #expect(sessions.running == [tabID(1, 2)])
        #expect(store.state.workspaces[0].selectedTab == tabID(1, 2))
    }

    @Test func closingIdleTabsToTheRightClosesThemAtOnce() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.newTab)

        store.send(.tabs(.requestCloseTabsToTheRight(tabID(1, 1)), in: 1))

        #expect(questions.calls.isEmpty)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.workspaces[0].selectedTab == tabID(1, 1))
    }

    @Test func windowThatIsAboutToCloseStaysAndAsksTheAppToQuit() {
        var quitRequests = 0

        store.quit = { quitRequests += 1 }
        store.send(.windowAppeared)

        store.send(.requestCloseWindow)

        #expect(!store.state.windowMayClose)
        #expect(quitRequests == 1)
    }

    @Test func windowThatIsAboutToCloseWhileAQuestionIsOpenStaysAndAsksNothing() {
        var quitRequests = 0

        store.quit = { quitRequests += 1 }
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        store.send(.requestCloseWindow)

        #expect(!store.state.windowMayClose)
        #expect(quitRequests == 0)
    }

    @Test func windowMayCloseOnceTheAppIsQuitting() {
        var quitRequests = 0

        store.quit = { quitRequests += 1 }
        store.send(.windowAppeared)
        store.send(.quitRequested(isSystemShutdown: false))

        store.send(.requestCloseWindow)

        #expect(store.state.windowMayClose)
        #expect(quitRequests == 0)
    }

    // MARK: Quitting

    @Test func quittingWithNothingRunningQuitsAtOnce() {
        store.send(.windowAppeared)

        store.send(.quitRequested(isSystemShutdown: false))

        #expect(store.state.quitReply == .now)
        #expect(questions.calls.isEmpty)
    }

    @Test func quittingWithSomethingRunningAsksAboutEveryTabInTheWindow() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 2)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        store.send(.quitRequested(isSystemShutdown: false))

        #expect(store.state.quitReply == .later)
        #expect(questions.calls == [.ask(CloseConfirmation(target: .app, processNames: ["claude", "vim"]))])
    }

    @Test func answerToTheQuitQuestionReachesTheApp() {
        var answers: [Bool] = []

        store.answerQuit = { answers.append($0) }
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.quitRequested(isSystemShutdown: false))
        questions.answer(false)

        #expect(answers == [false])
        #expect(store.state.quitReply == .cancel)

        store.send(.quitRequested(isSystemShutdown: false))
        questions.answer(true)

        #expect(answers == [false, true])
        #expect(store.state.quitReply == .now)
    }

    @Test func quittingWithNothingRunningDoesNotAnswerAnAppThatIsNotWaiting() {
        var answers: [Bool] = []

        store.answerQuit = { answers.append($0) }
        store.send(.windowAppeared)

        store.send(.quitRequested(isSystemShutdown: false))

        #expect(answers.isEmpty)
    }

    @Test func systemShutdownQuitsWithoutAskingWhateverIsRunning() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.quitRequested(isSystemShutdown: true))

        #expect(store.state.quitReply == .now)
        #expect(questions.calls.isEmpty)
    }

    @Test func quittingWhileAnotherQuestionIsOpenIsIgnored() {
        store.send(.windowAppeared)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.requestCloseTab(tabID(1, 1)), in: 1))

        store.send(.quitRequested(isSystemShutdown: false))

        #expect(store.state.quitReply == .cancel)
        #expect(questions.calls == [.ask(CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"]))])
    }

    // MARK: Saved layout

    @Test func windowAppearingBringsBackTheSavedLayoutAndStartsItsShells() {
        layouts.layout = SavedLayout(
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
                    tabs: [SavedTab(number: 1), SavedTab(number: 2, name: "Deploy")],
                    selectedTab: 2,
                    createdTabCount: 2
                ),
            ],
            selection: 5,
            createdCount: 5
        )

        store.send(.windowAppeared)

        #expect(store.state.workspaces.map(\.name) == ["Build server", nil])
        #expect(store.state.selection == 5)
        #expect(store.state.selectedWorkspace?.selectedTab == tabID(5, 2))
        #expect(sessions.running == [tabID(2, 3), tabID(5, 1), tabID(5, 2)])
    }

    @Test func changingTheLayoutSavesIt() {
        store.send(.windowAppeared)

        store.send(.newTab)

        #expect(layouts.layout == store.state.layout)
        #expect(layouts.layout?.workspaces[0].tabs.count == 2)
    }

    @Test func terminalTitleIsNotSaved() {
        store.send(.windowAppeared)
        store.send(.newTab)

        let saveCount = layouts.saveCount

        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        #expect(layouts.saveCount == saveCount)
    }

    @Test func whatWasSavedComesBackInANewStore() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)
        store.send(.newTab)
        store.send(.workspace(1, .rename("Build server")))
        store.send(.tabs(.renameTab(tabID(2, 2), "Deploy"), in: 2))
        store.send(.tabs(.selectTab(tabID(2, 1)), in: 2))

        let relaunched = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing()
        )

        relaunched.send(.windowAppeared)

        #expect(relaunched.state.layout == store.state.layout)
        #expect(relaunched.state.workspaces.map(\.name) == ["Build server", nil])
    }

    @Test func unreadableLayoutStartsWithTheFirstWorkspace() {
        layouts.error = .unreadable(reason: "damaged")

        store.send(.windowAppeared)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(store.state.layoutPhase == .failed(message: LayoutError.unreadable(reason: "damaged").message))
        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func failedSaveIsRecordedAndTheWindowCarriesOn() {
        store.send(.windowAppeared)
        layouts.error = .unwritable(reason: "disk full")

        store.send(.newTab)

        #expect(store.state.workspaces[0].tabs.count == 2)
        #expect(store.state.layoutPhase == .failed(message: LayoutError.unwritable(reason: "disk full").message))
    }

    @Test func layoutThatMustBeLeftAloneIsNeverSavedOver() {
        let newer = SavedLayout(
            workspaces: [SavedWorkspace(id: 7, tabs: [SavedTab(number: 1)], createdTabCount: 1)],
            selection: 7,
            createdCount: 7
        )

        layouts.layout = newer
        layouts.error = .inaccessible(reason: "newer")

        store.send(.windowAppeared)

        // The file can be written again, but this launch must not write it.
        layouts.error = nil
        store.send(.newTab)
        store.send(.workspace(1, .rename("Notes")))
        store.send(.reloadConfig)
        store.send(.appWillQuit)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(layouts.layout == newer)
        #expect(layouts.saveCount == 0)
    }

    @Test func failureIsOverOnceASaveWorksAgain() {
        store.send(.windowAppeared)
        layouts.error = .unwritable(reason: "disk full")
        store.send(.newTab)

        layouts.error = nil
        store.send(.workspace(1, .rename("Notes")))

        #expect(store.state.layoutPhase == .loaded)
        #expect(layouts.layout == store.state.layout)
    }

    @Test func shellEndingWhileTheAppQuitsIsNotForgotten() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.appWillQuit)

        // What the terminal reports when its shell exits.
        sessions.onEvent(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60)))

        #expect(layouts.layout?.workspaces[0].tabs.map(\.number) == [1, 2])
    }

    // MARK: Saving once for several changes

    @Test func severalChangesEndInOneSaveOfTheLastState() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true

        store.send(.newTab)
        store.send(.addWorkspace)
        store.send(.workspace(2, .rename("Notes")))
        store.send(.tabs(.selectTab(tabID(1, 1)), in: 1))

        #expect(layouts.saveCount == 0)
        #expect(layoutSaves.isPending)

        layoutSaves.fire()

        #expect(layouts.calls == [.load, .save(store.state.layout)])
    }

    @Test func shellsAreAskedWhereTheyAreWhenTheSaveIsDueNotWhenTheLayoutChanges() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true

        store.send(.newTab)

        // The shell moves after the change, while the save is waiting.
        sessions.directories[tabID(1, 1)] = "/tmp"

        #expect(store.state.workspaces[0].tabs[0].directory == nil)

        layoutSaves.fire()

        #expect(store.state.workspaces[0].tabs[0].directory == "/tmp")
        #expect(layouts.layout?.workspaces[0].tabs[0].directory == "/tmp")
    }

    @Test func saveWithTheDirectoriesItFoundSchedulesNoSecondSave() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true
        sessions.directories[tabID(1, 1)] = "/tmp"

        store.send(.newTab)

        let scheduled = layoutSaves.scheduleCount

        layoutSaves.fire()

        #expect(layoutSaves.scheduleCount == scheduled)
        #expect(!layoutSaves.isPending)
        #expect(layouts.saveCount == 1)
    }

    @Test func quittingSavesAtOnceAndDropsTheSaveThatWasWaiting() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true

        store.send(.newTab)
        store.send(.appWillQuit)

        #expect(layouts.calls == [.load, .save(store.state.layout)])
        #expect(!layoutSaves.isPending)

        layoutSaves.fire()

        #expect(layouts.saveCount == 1)
    }

    @Test func saveThatComesDueAfterSavingWasTurnedOffSavesNothing() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true

        store.send(.newTab)
        store.send(.configLoaded(Config(values: ["window-save-state": ["never"]])))

        layoutSaves.fire()

        #expect(layouts.saveCount == 0)
    }

    @Test func changeThatLeavesTheLayoutAloneSchedulesNoSave() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true

        store.send(.focusTerminal)
        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        #expect(!layoutSaves.isPending)
    }

    // MARK: Directories

    @Test func savingRecordsWhereEveryShellIs() {
        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        // Any change to the layout saves it, and with it the directories.
        store.send(.workspace(1, .rename("Notes")))

        #expect(store.state.directory(of: tabID(1, 1)) == "/Users/me/src")
        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == ["/Users/me/src"])
    }

    @Test func quittingSavesWhereEveryShellIs() {
        store.send(.windowAppeared)
        store.send(.newTab)
        sessions.directories[tabID(1, 2)] = "/tmp"

        store.send(.appWillQuit)

        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == [nil, "/tmp"])
        #expect(store.state.layoutPhase == .closed)
    }

    @Test func restoredTabStartsItsShellInItsSavedDirectory() {
        layouts.layout = SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 1,
                    tabs: [SavedTab(number: 1, directory: "/Users/me/src"), SavedTab(number: 2)],
                    selectedTab: 1,
                    createdTabCount: 2
                ),
            ],
            selection: 1,
            createdCount: 1
        )

        store.send(.windowAppeared)

        #expect(sessions.startDirectories == [tabID(1, 1): "/Users/me/src"])
    }

    @Test func newTabStartsItsShellWhereTheSelectedTabsShellIs() {
        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.newTab)

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1), tabID(1, 2)])
        #expect(sessions.startDirectories == [tabID(1, 2): "/Users/me/src"])
        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == ["/Users/me/src", "/Users/me/src"])
    }

    @Test func newTabFromTheTabStripStartsThereToo() {
        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        // What the "+" in the tab strip sends.
        store.send(.tabs(.newTab, in: 1))

        #expect(sessions.startDirectories == [tabID(1, 2): "/Users/me/src"])
    }

    @Test func newTabFollowsTheSelectedTabNotTheLastOne() {
        store.send(.windowAppeared)
        store.send(.newTab)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"
        sessions.directories[tabID(1, 2)] = "/tmp"
        store.send(.tabs(.selectTab(tabID(1, 1)), in: 1))

        store.send(.newTab)

        #expect(sessions.startDirectories[tabID(1, 3)] == "/Users/me/src")
    }

    @Test func newTabStartsAtHomeWhenTheSelectedTabsShellCannotTell() {
        store.send(.windowAppeared)

        store.send(.newTab)

        #expect(store.state.workspaces[0].tabs.count == 2)
        #expect(sessions.startDirectories.isEmpty)
    }

    @Test func newWorkspaceStartsAtHome() {
        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.addWorkspace)

        #expect(sessions.startDirectories.isEmpty)
    }

    @Test func directoryComesBackInANewStore() {
        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"
        store.send(.appWillQuit)

        let relaunchedSessions = FakeTerminalSessions()
        let relaunched = WorkspacesStore(
            sessions: relaunchedSessions,
            configLoader: FixedConfigLoader(),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing()
        )

        relaunched.send(.windowAppeared)

        #expect(relaunchedSessions.startDirectories == [tabID(1, 1): "/Users/me/src"])
    }

    // MARK: Ghostty settings

    @Test func firstLaunchWithGhosttySettingsOffersToCopyThemOnce() {
        ghostty.hasSettingsToCopy = true

        store.send(.windowAppeared)

        #expect(store.isOfferingGhosttyImport)
        #expect(ghostty.calls == [.rememberOffer])
        #expect(!ghostty.isAvailable)
    }

    @Test func launchWithNothingToCopyAsksNothing() {
        store.send(.windowAppeared)

        #expect(!store.isOfferingGhosttyImport)
        #expect(ghostty.calls.isEmpty)
    }

    @Test func copyingTheSettingsReadsThemAtOnce() {
        ghostty.hasSettingsToCopy = true
        store.send(.windowAppeared)

        let appliedBefore = sessions.calls.count { $0 == .apply(config) }

        store.send(.ghosttyImport(.accepted))

        #expect(ghostty.calls == [.rememberOffer, .copy])
        #expect(!store.isOfferingGhosttyImport)
        #expect(sessions.calls.count { $0 == .apply(config) } == appliedBefore + 1)
    }

    @Test func notNowCopiesNothingAndIsNotAskedAgain() {
        ghostty.hasSettingsToCopy = true
        store.send(.windowAppeared)

        // What the alert does when it is dismissed.
        store.isOfferingGhosttyImport = false

        #expect(ghostty.calls == [.rememberOffer])
        #expect(!store.isOfferingGhosttyImport)
        #expect(!ghostty.isAvailable)
    }

    @Test func failedCopyIsShownUntilItIsDismissed() {
        ghostty.hasSettingsToCopy = true
        ghostty.error = .unwritable(reason: "disk full")
        store.send(.windowAppeared)

        store.send(.ghosttyImport(.accepted))

        #expect(store.ghosttyImportFailure == "The settings could not be written: disk full")

        store.ghosttyImportFailure = nil

        #expect(store.state.ghosttyImport == .idle)
    }

    // MARK: Search

    @Test func typingInTheFindBarSearchesTheTerminalAndShowsWhereTheMatchIs() {
        store.send(.windowAppeared)
        sessions.searchMatches = SearchMatches(index: 2, total: 14)

        store.send(AppCommand.startSearch.action)
        store.send(.tabs(.search(.textChanged("Error"), in: tabID(1, 1)), in: 1))

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "Error", isCaseSensitive: true, .latest))
        #expect(store.state.workspaces[0].tabs[0].search == TabSearch(text: "Error", matches: SearchMatches(index: 2, total: 14)))
    }

    @Test func searchTextPropertyReadsAndWritesTheSearchOfItsTab() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.tabs(.search(.start, in: tabID(1, 1)), in: 1))

        store[searchTextOf: tabID(1, 1)] = "error"

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "error", isCaseSensitive: false, .latest))
        #expect(store[searchTextOf: tabID(1, 1)] == "error")

        // The other tab has no find bar, and no tab has no text.
        #expect(store[searchTextOf: tabID(1, 2)] == "")
        #expect(store[searchTextOf: nil] == "")
    }

    @Test func searchTextWrittenForATabWithoutAFindBarChangesNothing() {
        store.send(.windowAppeared)

        let before = (store.state, sessions.calls)

        store[searchTextOf: tabID(1, 1)] = "error"
        store[searchTextOf: nil] = "error"

        #expect(store.state == before.0)
        #expect(sessions.calls == before.1)
    }

    @Test func findNextAndPreviousAskTheTerminalAndUpdateTheCounter() {
        store.send(.windowAppeared)
        store.send(AppCommand.startSearch.action)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))

        sessions.searchMatches = SearchMatches(index: 3, total: 14)
        store.send(AppCommand.navigateSearch(.next).action)

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "error", isCaseSensitive: false, .next))
        #expect(store.state.workspaces[0].tabs[0].search?.matches == SearchMatches(index: 3, total: 14))

        sessions.searchMatches = SearchMatches(index: 2, total: 14)
        store.send(AppCommand.navigateSearch(.previous).action)

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "error", isCaseSensitive: false, .previous))
        #expect(store.state.workspaces[0].tabs[0].search?.matches == SearchMatches(index: 2, total: 14))
    }

    @Test func hidingTheFindBarClearsTheTerminalsSearchAndGivesItTheKeyboard() {
        store.send(.windowAppeared)
        store.send(AppCommand.startSearch.action)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))

        store.send(AppCommand.endSearch.action)

        #expect(sessions.calls.suffix(2) == [.clearSearch(tabID(1, 1)), .focus(tabID(1, 1))])
        #expect(store.state.workspaces[0].tabs[0].search == nil)
    }

    @Test func usingTheSelectionSearchesForWhatIsSelectedInTheTerminal() {
        store.send(.windowAppeared)
        sessions.selections[tabID(1, 1)] = "banana"
        sessions.searchMatches = SearchMatches(index: 1, total: 2)

        store.send(AppCommand.searchSelection.action)

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "banana", isCaseSensitive: false, .latest))
        #expect(store.state.workspaces[0].tabs[0].search == TabSearch(text: "banana", matches: SearchMatches(index: 1, total: 2)))
    }

    @Test func usingTheSelectionWithoutOneDoesNothing() {
        store.send(.windowAppeared)

        let before = sessions.calls

        store.send(AppCommand.searchSelection.action)

        #expect(sessions.calls == before)
        #expect(store.state.workspaces[0].tabs[0].search == nil)
    }

    @Test func searchStaysWithTheTabItWasOpenedIn() {
        store.send(.windowAppeared)
        store.send(AppCommand.startSearch.action)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))
        store.send(.newTab)

        #expect(store.state.workspaces[0].selectedSearch == nil)

        store.send(.tabs(.selectTab(tabID(1, 1)), in: 1))

        #expect(store.state.workspaces[0].selectedSearch?.text == "error")
    }

    @Test func searchingSchedulesNoSaveOfTheLayout() {
        store.send(.windowAppeared)
        layoutSaves.holdsSaves = true

        store.send(AppCommand.startSearch.action)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))
        store.send(AppCommand.endSearch.action)

        #expect(!layoutSaves.isPending)
    }

    // MARK: Renaming

    @Test func renamingGoesIntoTheState() {
        store.send(.windowAppeared)

        store.send(.workspace(1, .rename("Build server")))
        store.send(.tabs(.renameTab(tabID(1, 1), "Deploy"), in: 1))

        #expect(store.state.workspaces[0].displayName(following: .tab) == "Build server")
        #expect(store.state.workspaces[0].tabs[0].label == "Deploy")
    }

    @Test func clearScreenCommandClearsTheSelectedTabsTerminal() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.tabs(.selectTab(tabID(1, 1)), in: 1))

        // What ⌘K sends.
        store.send(AppCommand.clearScreen.action)

        #expect(sessions.cleared == [tabID(1, 1)])
    }

    @Test func focusingTheTerminalFocusesTheSelectedTabsSession() {
        store.send(.windowAppeared)
        store.send(.newTab)

        store.send(.focusTerminal)

        #expect(sessions.focused == [tabID(1, 2)])
    }

    // MARK: Settings

    /// A store whose config holds one setting, already read as it is at launch.
    private func makeStore(_ key: String, _ value: String) -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: Config(values: [key: [value]])),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing()
        )

        store.send(.appearanceChanged(isDark: false))

        return store
    }

    @Test func layoutIsNeitherReadNorSavedWhenKeepingItIsOff() {
        let saved = SavedLayout(
            workspaces: [
                SavedWorkspace(id: 4, name: "Build server", tabs: [SavedTab(number: 2)], createdTabCount: 2),
            ],
            selection: 4,
            createdCount: 4
        )

        layouts.layout = saved

        let store = makeStore("window-save-state", "never")

        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.appWillQuit)

        #expect(store.state.workspaces.map(\.title) == ["Workspace 1"])
        #expect(layouts.layout == saved)
        #expect(layouts.saveCount == 0)
    }

    @Test func newTabStartsAtHomeWhenInheritingIsOff() {
        let store = makeStore("tab-inherit-working-directory", "false")

        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.newTab)

        #expect(store.state.workspaces[0].tabs.count == 2)
        #expect(sessions.startDirectories.isEmpty)
    }

    @Test func directoriesAreNotSavedWhenRestoringThemIsOff() {
        let store = makeStore("tab-restore-working-directory", "false")

        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.appWillQuit)

        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == [nil])
    }

    @Test func directoryFoundAfterACommandIsSaved() {
        store.send(.windowAppeared)
        sessions.directories[tabID(1, 1)] = "/tmp"

        // What the terminal reports shortly after Return was pressed in it.
        sessions.onEvent(tabID(1, 1), .commandEntered(directory: "/tmp"))

        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == ["/tmp"])
    }

    @Test func reloadingReadsTheConfigAgainAndAppliesIt() {
        let loader = ChangingConfigLoader()
        let store = WorkspacesStore(
            sessions: sessions,
            configLoader: loader,
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing()
        )

        store.send(.appearanceChanged(isDark: true))
        loader.config = Config(values: ["tab-numbering": ["true"]])

        store.send(.reloadConfig)

        #expect(store.state.config.numbersTabs)
        #expect(loader.loadedForDark == [true, true])
        #expect(sessions.appliedConfigs.last == loader.config)
    }

    // MARK: Sidebar

    @Test func sidebarPropertyReadsAndWritesTheState() {
        store.send(.windowAppeared)

        // What the split view does when the person hides the sidebar.
        store.isSidebarHidden = true

        #expect(store.state.isSidebarHidden)
        #expect(store.isSidebarHidden)
        #expect(layouts.layout?.isSidebarHidden == true)
    }

    @Test func togglingTheSidebarIsSavedAndComesBack() {
        store.send(.windowAppeared)
        store.send(.toggleSidebar)

        let relaunched = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSessions: FakeClaudeSessionListing()
        )

        relaunched.send(.windowAppeared)

        #expect(relaunched.state.isSidebarHidden)
    }

    @Test func commandFromTheMenuSelectsATabOfTheSelectedWorkspace() {
        store.send(.windowAppeared)
        store.send(.newTab)
        store.send(.newTab)

        // What ⌘1 sends.
        store.send(AppCommand.goToTab(1).action)

        #expect(store.state.selectedWorkspace?.selectedTab == tabID(1, 1))
    }

    // MARK: Telling the views

    @Test func actionThatChangesTheStateTellsWhoReadsIt() {
        store.send(.windowAppeared)

        let wasTold = isToldOfChange(to: store.state) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        #expect(wasTold)
    }

    @Test func actionThatChangesNothingTellsNobody() {
        store.send(.windowAppeared)
        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        // A program that reports the title it already has, as Claude Code does many times.
        let wasTold = isToldOfChange(to: store.state) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        #expect(!wasTold)
    }

    // MARK: Selection

    @Test func selectionPropertyReadsAndWritesTheState() {
        store.send(.windowAppeared)
        store.send(.addWorkspace)

        store.selection = 1

        #expect(store.state.selection == 1)
        #expect(store.selection == 1)
    }
}

/// A config loader whose answer a test can change between loads, as editing the file does.
@MainActor
private final class ChangingConfigLoader: ConfigLoading {
    var config = Config()

    /// The appearance each load was asked for, in order.
    private(set) var loadedForDark: [Bool] = []

    func load(isDark: Bool) -> Config {
        loadedForDark.append(isDark)

        return config
    }
}
