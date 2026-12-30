//
//  WorkspacesStoreTests.swift
//  ZuttoTests
//

import Foundation
import SidebarOutline
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// The store carries out the effects the reducer returns. These tests run it against
/// fakes, so no shell is started and no file is read.
@MainActor
struct WorkspacesStoreTests {
    private let sessions = FakeTerminalSessions()
    private let layouts = InMemoryLayoutStore()
    private let layoutSaves = FakeLayoutSaveSchedule()
    private let sounds = FakeSoundPlayer()
    private let questions = FakeCloseQuestions()
    private let app = FakeAppTermination()
    private let ghostty = FakeGhosttyConfigImporter()
    private let remotes = FakeRemoteMachinesLoader()
    private let config = Config.inAppView(["font-size": ["18"]])
    private let configLoader: FixedConfigLoader
    private let store: WorkspacesStore

    init() {
        configLoader = FixedConfigLoader(config: config)
        store = WorkspacesStore(
            sessions: sessions,
            configLoader: configLoader,
            layoutStore: layouts,
            layoutSaves: layoutSaves,
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: sounds,
            closeQuestions: questions,
            app: app,
            ghosttyImporter: ghostty,
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: remotes,
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )
    }

    // MARK: Settings

    /// The previews' store is the old view: one workspace of the window's own.
    @Test func previewStoreShowsOneWorkspaceOfTheOldView() {
        let preview = WorkspacesStore.preview()

        #expect(preview.state.workspaces.count == 1)
        #expect(!preview.state.usesCatalogOnThisMac)
    }

    @Test func settingsCommandOpensTheConfigOnce() async {
        store.appear()
        store.perform(.openConfig)

        await waitUntil { configLoader.openedForEditing == 1 }

        #expect(configLoader.openedForEditing == 1)
        #expect(store.state.configOpenFailure == nil)
    }

    @Test func configThatCannotBeOpenedIsSaidInTheWindow() async {
        configLoader.openError = .noEditor

        store.appear()
        store.perform(.openConfig)

        await waitUntil { store.state.configOpenFailure != nil }

        #expect(store.state.configOpenFailure == ConfigFileError.noEditor.message)
    }

    // MARK: Attention

    @Test func tabInTheBackgroundThatAsksForAttentionIsHeard() {
        store.appear()
        store.perform(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played == [.bundled("attention-needs-input")])
    }

    @Test func tabInFrontWhoseProgramFinishesIsNotHeard() {
        store.appear()

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.done)))

        #expect(sounds.played.isEmpty)
    }

    @Test func tabInFrontWhoseProgramNeedsInputIsHeard() {
        store.appear()

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played == [.bundled("attention-needs-input")])
    }

    @Test func tabThatAsksAgainRightAwayIsHeardOnce() {
        store.appear()
        store.perform(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.working)))
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))

        #expect(sounds.played == [.bundled("attention-needs-input")])
        #expect(store.state.workspaces[0].tabs[0].attention == .needsInput)
    }

    @Test func twoTabsThatAskRightAfterEachOtherAreBothHeard() {
        store.appear()
        store.perform(.newTab)
        store.perform(.newTab)

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked)))
        sessions.onEvent(tabID(1, 2), .programStatusChanged(.claudeCode(.done)))

        #expect(sounds.played == [.bundled("attention-needs-input"), .bundled("attention-finished")])
    }

    @Test func soundThatCannotBeFoundLeavesTheMarkAndPlaysNothing() {
        sounds.missing = [.bundled("attention-needs-input")]

        store.appear()
        store.perform(.newTab)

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
        store.appear()

        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func addingTabStartsItsSession() {
        store.appear()
        store.perform(.newTab)

        #expect(sessions.running == [tabID(1, 1), tabID(1, 2)])
    }

    @Test func closingTabEndsItsSession() {
        store.appear()
        store.perform(.newTab)
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func closingWorkspaceEndsTheSessionsOfItsTabs() {
        store.appear()
        store.send(.addWorkspace)
        store.send(.workspace(1, .closeRequested))

        #expect(sessions.running == [tabID(2, 1)])
    }

    @Test func openingAndClosingAsksTheTerminalsForExactlyThis() {
        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)
        store.send(.workspace(1, .closeRequested))

        // The whole list: nothing else was started, ended, focused or cleared.
        #expect(sessions.calls == [
            .apply(config),
            .start(tabID(1, 1), shell: .direct, directory: nil),
            .start(tabID(1, 2), shell: .direct, directory: nil),
            .start(tabID(2, 1), shell: .direct, directory: nil),
            .end(tabID(1, 1)),
            .end(tabID(1, 2)),
        ])
    }

    @Test func shellThatEndsRightAfterItStartsKeepsItsTabAndShowsAMessage() {
        store.appear()

        // What the terminal reports when its shell dies at startup.
        sessions.onEvent(tabID(1, 1), .exited(code: 127, ranFor: .milliseconds(30)))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(sessions.calls == [
            .apply(config),
            .start(tabID(1, 1), shell: .direct, directory: nil),
            .showExitMessage(tabID(1, 1), code: 127),
        ])
    }

    @Test func layoutStoreIsAskedForExactlyThis() {
        store.appear()
        store.send(.workspace(1, .rename("Notes")))

        #expect(layouts.calls == [.load, .save(store.state.layout)])
    }

    @Test func shellExitingClosesItsTab() {
        store.appear()
        store.perform(.newTab)

        // What the terminal reports when its shell exits.
        sessions.onEvent(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 2)])
        #expect(sessions.running == [tabID(1, 2)])
    }

    @Test func terminalTitleBecomesTheTabTitle() {
        store.appear()

        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        #expect(store.state.workspaces[0].tabs[0].title == "vim")
    }

    @Test func appearanceChangeLoadsTheConfigAndAppliesItToTheTerminals() {
        store.send(.config(.appearanceChanged(isDark: true)))

        #expect(store.state.config == config)
        #expect(sessions.appliedConfigs == [config])
    }

    @Test func closeCommandWithoutTabsQuits() {
        store.perform(.closeTab)

        #expect(app.calls == [.quit])
    }

    @Test func closeTabCommandInAnEmptyWorkspaceAmongOthersClosesThatWorkspace() {
        store.send(.config(.loaded(Config(values: ["workspace-close-on-last-tab": ["false"]]))))
        store.appear()
        store.send(.addWorkspace)
        store.send(.tabs(.tab(tabID(2, 1), .closeRequested), in: 2))

        // What ⌘W sends.
        store.perform(.closeTab)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(app.calls.isEmpty)
    }

    @Test func exitInTheLastTabClosesItsWorkspace() {
        store.appear()
        store.send(.addWorkspace)

        sessions.onEvent(tabID(2, 1), .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(store.state.selection == 1)
        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func closeTabCommandOnABusyLastTabAsksOnceAndClosesTheWorkspaceWithIt() {
        store.appear()
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(2, 1)] = "claude"

        store.perform(.closeTab)
        questions.answer(true)

        #expect(questions.calls == [.ask(CloseConfirmation(target: .tab(tabID(2, 1)), processNames: ["claude"]))])
        #expect(store.state.workspaces.map(\.id) == [1])
    }

    // MARK: Asking before closing

    @Test func askingToCloseAnIdleTabClosesIt() {
        store.appear()
        store.perform(.newTab)

        store.send(.tabs(.tab(tabID(1, 2), .closeRequested), in: 1))

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1)])
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closing.confirmation == nil)
        #expect(questions.calls.isEmpty)
    }

    @Test func askingToCloseABusyTabAsksFirst() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        #expect(store.state.workspaces[0].tabs.count == 1)
        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closing.confirmation == question)
        #expect(questions.calls == [.ask(question)])
    }

    @Test func commandWOnABusyTabAsksFirst() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.perform(.closeTab)

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(store.state.closing.confirmation?.target == .tab(tabID(1, 1)))
    }

    @Test func askingToCloseAnIdleWorkspaceClosesIt() {
        store.appear()
        store.send(.addWorkspace)

        store.send(.workspace(1, .closeRequested))

        #expect(store.state.workspaces.map(\.id) == [2])
        #expect(sessions.running == [tabID(2, 1)])
    }

    @Test func askingToCloseABusyWorkspaceNamesOnlyItsOwnProcesses() {
        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 2)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        store.send(.workspace(1, .closeRequested))

        #expect(store.state.workspaces.count == 2)
        #expect(store.state.closing.confirmation == CloseConfirmation(target: .workspace(1), processNames: ["claude"]))
    }

    @Test func closeWorkspaceCommandClosesTheSelectedIdleWorkspace() {
        store.appear()
        store.send(.addWorkspace)

        // What ⌥⌘W sends.
        store.perform(.closeWorkspace)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(sessions.running == [tabID(1, 1)])
    }

    /// Through the store as well: what was selected is noted by the actions the store
    /// takes, though the history is no part of what the state compares.
    @Test func closeWorkspaceCommandSelectsTheWorkspaceSelectedBefore() {
        store.appear()
        store.send(.addWorkspace)
        store.send(.addWorkspace)
        store.send(.selectWorkspace(1))
        store.send(.selectWorkspace(2))

        store.perform(.closeWorkspace)

        #expect(store.state.workspaces.map(\.id) == [1, 3])
        #expect(store.state.selection == 1)
    }

    @Test func closeWorkspaceCommandAsksFirstWhenSomethingIsRunning() {
        store.appear()
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(2, 1)] = "claude"

        store.perform(.closeWorkspace)

        #expect(store.state.workspaces.count == 2)
        #expect(store.state.closing.confirmation == CloseConfirmation(target: .workspace(2), processNames: ["claude"]))
    }

    @Test func askingToCloseTheWindowAsksTheAppToQuit() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.closing(.windowCloseRequested))

        // The question follows when the app passes the request back as `quitRequested`.
        #expect(app.calls == [.quit])
        #expect(store.state.closing.confirmation == nil)
    }

    @Test func confirmingClosesTheBusyTabAndEndsItsSession() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        questions.answer(true)

        #expect(store.state.workspaces[0].tabs.isEmpty)
        #expect(sessions.running.isEmpty)
        #expect(store.state.closing.confirmation == nil)
    }

    @Test func answeringNoKeepsEverything() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        questions.answer(false)

        #expect(store.state.workspaces[0].tabs.count == 1)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.closing.confirmation == nil)
    }

    @Test func secondCloseRequestWhileAQuestionIsOpenAsksNothingAndClosesNothing() {
        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        // ⌘W on the idle tab of workspace 2, ⌥⌘W and ⇧⌘W.
        store.perform(.closeTab)
        store.perform(.closeWorkspace)
        store.perform(.closeWindow)

        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"])

        #expect(questions.calls == [.ask(question)])
        #expect(store.state.closing.confirmation == question)
        #expect(sessions.running == [tabID(1, 1), tabID(1, 2), tabID(2, 1)])
    }

    @Test func tabThatClosesOnItsOwnTakesItsQuestionOffTheScreen() {
        store.appear()
        store.perform(.newTab)
        sessions.runningProcesses[tabID(1, 1)] = "sleep"
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        sessions.onEvent(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60)))

        let question = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["sleep"])

        #expect(questions.calls == [.ask(question), .withdraw])
        #expect(store.state.closing.confirmation == nil)
    }

    @Test func closingOtherTabsAsksOnceNamingWhatRunsInAllOfThem() {
        store.appear()
        store.perform(.newTab)
        store.perform(.newTab)
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        sessions.runningProcesses[tabID(1, 2)] = "vim"
        sessions.runningProcesses[tabID(1, 3)] = "top"

        store.send(.tabs(.tab(tabID(1, 2), .closeOthersRequested), in: 1))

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
        store.appear()
        store.perform(.newTab)
        store.perform(.newTab)

        store.send(.tabs(.tab(tabID(1, 1), .closeToTheRightRequested), in: 1))

        #expect(questions.calls.isEmpty)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.workspaces[0].selectedTab == tabID(1, 1))
    }

    @Test func windowThatIsAboutToCloseStaysAndAsksTheAppToQuit() {
        store.appear()

        store.send(.closing(.windowCloseRequested))

        #expect(!store.state.closing.windowMayClose)
        #expect(app.calls == [.quit])
    }

    @Test func windowThatIsAboutToCloseWhileAQuestionIsOpenStaysAndAsksNothing() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        store.send(.closing(.windowCloseRequested))

        #expect(!store.state.closing.windowMayClose)
        #expect(app.calls.isEmpty)
    }

    @Test func windowMayCloseOnceTheAppIsQuitting() {
        store.appear()
        store.send(.closing(.quitRequested(isSystemShutdown: false)))

        store.send(.closing(.windowCloseRequested))

        // The app was told that it quits, and is not asked to quit a second time.
        #expect(store.state.closing.windowMayClose)
        #expect(app.calls == [.answer(true)])
    }

    // MARK: Quitting

    @Test func quittingWithNothingRunningTellsTheAppAtOnceThatItQuits() {
        store.appear()

        store.send(.closing(.quitRequested(isSystemShutdown: false)))

        #expect(app.calls == [.answer(true)])
        #expect(store.state.closing.isQuitting)
        #expect(questions.calls.isEmpty)
    }

    @Test func quittingWithSomethingRunningAsksAboutEveryTabInTheWindow() {
        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)
        sessions.runningProcesses[tabID(1, 2)] = "claude"
        sessions.runningProcesses[tabID(2, 1)] = "vim"

        store.send(.closing(.quitRequested(isSystemShutdown: false)))

        // The app has no answer yet: it comes with the person's.
        #expect(app.calls.isEmpty)
        #expect(questions.calls == [.ask(CloseConfirmation(target: .app, processNames: ["claude", "vim"]))])
    }

    @Test func answerToTheQuitQuestionReachesTheApp() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.closing(.quitRequested(isSystemShutdown: false)))
        questions.answer(false)

        #expect(app.calls == [.answer(false)])
        #expect(!store.state.closing.isQuitting)

        store.send(.closing(.quitRequested(isSystemShutdown: false)))
        questions.answer(true)

        #expect(app.calls == [.answer(false), .answer(true)])
        #expect(store.state.closing.isQuitting)
    }

    @Test func systemShutdownQuitsWithoutAskingWhateverIsRunning() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"

        store.send(.closing(.quitRequested(isSystemShutdown: true)))

        #expect(app.calls == [.answer(true)])
        #expect(questions.calls.isEmpty)
    }

    @Test func quittingWhileAnotherQuestionIsOpenIsIgnoredAndTheAppIsToldToCarryOn() {
        store.appear()
        sessions.runningProcesses[tabID(1, 1)] = "claude"
        store.send(.tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        store.send(.closing(.quitRequested(isSystemShutdown: false)))

        #expect(app.calls == [.answer(false)])
        #expect(questions.calls == [.ask(CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["claude"]))])
    }

    // MARK: Moving tabs

    /// Workspace 1 with tabs 1 and 2, which the window shows, and workspace 2 with tab 1.
    private func openTwoWorkspaces() {
        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)
        store.send(.selectWorkspace(1))
    }

    @Test func movedTabKeepsItsShellRunning() {
        openTwoWorkspaces()

        let before = sessions.calls

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        #expect(sessions.calls == before + [.move(tabID(1, 2), to: tabID(2, 2))])
        #expect(sessions.running == [tabID(1, 1), tabID(2, 2), tabID(2, 1)])
        #expect(store.state.workspaces.map { $0.tabs.map(\.id) } == [[tabID(1, 1)], [tabID(2, 1), tabID(2, 2)]])
    }

    @Test func terminalEventsOfAMovedTabReachItInItsNewWorkspace() {
        openTwoWorkspaces()

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        sessions.onEvent(tabID(2, 2), .titleChanged("vim"))

        #expect(store.state.workspaces[1].tabs[1].title == "vim")

        sessions.onEvent(tabID(2, 2), .exited(code: 0, ranFor: .seconds(60)))

        #expect(store.state.workspaces[1].tabs.map(\.id) == [tabID(2, 1)])
        #expect(sessions.calls.last == .end(tabID(2, 2)))
    }

    @Test func closingAMovedBusyTabNamesItsProcess() {
        openTwoWorkspaces()
        sessions.runningProcesses[tabID(1, 2)] = "vim"

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))
        store.send(.tabs(.tab(tabID(2, 2), .closeRequested), in: 2))

        #expect(store.state.closing.confirmation == CloseConfirmation(target: .tab(tabID(2, 2)), processNames: ["vim"]))
    }

    @Test func searchThatWaitsForTheTypingInAMovedTabIsDropped() async throws {
        let store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: InMemoryLayoutStore(),
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: .milliseconds(20)
        )

        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)
        store.send(.selectWorkspace(1))
        store.send(.tabs(.search(.start, in: tabID(1, 2)), in: 1))
        store.send(.tabs(.search(.textChanged("err"), in: tabID(1, 2)), in: 1))

        let before = sessions.calls

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        try await Task.sleep(for: .milliseconds(300))

        // The find bar closed before the move, and no search ran afterwards.
        #expect(sessions.calls == before + [.clearSearch(tabID(1, 2)), .move(tabID(1, 2), to: tabID(2, 2))])
    }

    @Test func whatWasSavedAfterAMoveComesBackInANewStore() {
        openTwoWorkspaces()
        store.send(.tabs(.tab(tabID(1, 2), .rename("Deploy")), in: 1))

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        let relaunched = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        relaunched.appear()

        #expect(relaunched.state.layout == store.state.layout)
        #expect(relaunched.state.workspaces[1].tabs.map(\.id) == [tabID(2, 1), tabID(2, 2)])
        #expect(relaunched.state.workspaces[1].tabs[1].name == "Deploy")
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

        store.appear()

        #expect(store.state.workspaces.map(\.name) == ["Build server", nil])
        #expect(store.state.selection == 5)
        #expect(store.state.selectedWorkspace?.selectedTab == tabID(5, 2))
        #expect(sessions.running == [tabID(2, 3), tabID(5, 1), tabID(5, 2)])
    }

    @Test func changingTheLayoutSavesIt() {
        store.appear()

        store.perform(.newTab)

        #expect(layouts.layout == store.state.layout)
        #expect(layouts.layout?.workspaces[0].tabs.count == 2)
    }

    @Test func terminalTitleIsNotSaved() {
        store.appear()
        store.perform(.newTab)

        let saveCount = layouts.saveCount

        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        #expect(layouts.saveCount == saveCount)
    }

    @Test func whatWasSavedComesBackInANewStore() {
        store.appear()
        store.send(.addWorkspace)
        store.perform(.newTab)
        store.send(.workspace(1, .rename("Build server")))
        store.send(.tabs(.tab(tabID(2, 2), .rename("Deploy")), in: 2))
        store.send(.tabs(.tab(tabID(2, 1), .select), in: 2))

        let relaunched = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        relaunched.appear()

        #expect(relaunched.state.layout == store.state.layout)
        #expect(relaunched.state.workspaces.map(\.name) == ["Build server", nil])
    }

    @Test func unreadableLayoutStartsWithTheFirstWorkspace() {
        layouts.error = .unreadable(reason: "damaged")

        store.appear()

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(store.state.layoutPhase == .failed(message: LayoutError.unreadable(reason: "damaged").message))
        #expect(sessions.running == [tabID(1, 1)])
    }

    @Test func failedSaveIsRecordedAndTheWindowCarriesOn() {
        store.appear()
        layouts.error = .unwritable(reason: "disk full")

        store.perform(.newTab)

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

        store.appear()

        // The file can be written again, but this launch must not write it.
        layouts.error = nil
        store.perform(.newTab)
        store.send(.workspace(1, .rename("Notes")))
        store.send(.config(.reloadRequested))
        store.send(.appWillQuit)

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(layouts.layout == newer)
        #expect(layouts.saveCount == 0)
    }

    @Test func failureIsOverOnceASaveWorksAgain() {
        store.appear()
        layouts.error = .unwritable(reason: "disk full")
        store.perform(.newTab)

        layouts.error = nil
        store.send(.workspace(1, .rename("Notes")))

        #expect(store.state.layoutPhase == .loaded)
        #expect(layouts.layout == store.state.layout)
    }

    @Test func shellEndingWhileTheAppQuitsIsNotForgotten() {
        store.appear()
        store.perform(.newTab)
        store.send(.appWillQuit)

        // What the terminal reports when its shell exits.
        sessions.onEvent(tabID(1, 1), .exited(code: 0, ranFor: .seconds(60)))

        #expect(layouts.layout?.workspaces[0].tabs.map(\.number) == [1, 2])
    }

    // MARK: Saving once for several changes

    @Test func severalChangesEndInOneSaveOfTheLastState() {
        store.appear()
        layoutSaves.holdsSaves = true

        store.perform(.newTab)
        store.send(.addWorkspace)
        store.send(.workspace(2, .rename("Notes")))
        store.send(.tabs(.tab(tabID(1, 1), .select), in: 1))

        #expect(layouts.saveCount == 0)
        #expect(layoutSaves.isPending)

        layoutSaves.fire()

        #expect(layouts.calls == [.load, .save(store.state.layout)])
    }

    @Test func shellsAreAskedWhereTheyAreWhenTheSaveIsDueNotWhenTheLayoutChanges() {
        store.appear()
        layoutSaves.holdsSaves = true

        store.perform(.newTab)

        // The shell moves after the change, while the save is waiting.
        sessions.directories[tabID(1, 1)] = "/tmp"

        #expect(store.state.workspaces[0].tabs[0].directory == nil)

        layoutSaves.fire()

        #expect(store.state.workspaces[0].tabs[0].directory == "/tmp")
        #expect(layouts.layout?.workspaces[0].tabs[0].directory == "/tmp")
    }

    @Test func saveWithTheDirectoriesItFoundSchedulesNoSecondSave() {
        store.appear()
        layoutSaves.holdsSaves = true
        sessions.directories[tabID(1, 1)] = "/tmp"

        store.perform(.newTab)

        let scheduled = layoutSaves.scheduleCount

        layoutSaves.fire()

        #expect(layoutSaves.scheduleCount == scheduled)
        #expect(!layoutSaves.isPending)
        #expect(layouts.saveCount == 1)
    }

    @Test func quittingSavesAtOnceAndDropsTheSaveThatWasWaiting() {
        store.appear()
        layoutSaves.holdsSaves = true

        store.perform(.newTab)
        store.send(.appWillQuit)

        #expect(layouts.calls == [.load, .save(store.state.layout)])
        #expect(!layoutSaves.isPending)

        layoutSaves.fire()

        #expect(layouts.saveCount == 1)
    }

    @Test func saveThatComesDueAfterSavingWasTurnedOffSavesNothing() {
        store.appear()
        layoutSaves.holdsSaves = true

        store.perform(.newTab)
        store.send(.config(.loaded(Config(values: ["window-save-state": ["never"]]))))

        layoutSaves.fire()

        #expect(layouts.saveCount == 0)
    }

    @Test func changeThatLeavesTheLayoutAloneSchedulesNoSave() {
        store.appear()
        layoutSaves.holdsSaves = true

        store.send(.tabs(.focusTerminal, in: 1))
        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        #expect(!layoutSaves.isPending)
    }

    // MARK: Directories

    @Test func savingRecordsWhereEveryShellIs() {
        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        // Any change to the layout saves it, and with it the directories.
        store.send(.workspace(1, .rename("Notes")))

        #expect(store.state.directory(of: tabID(1, 1)) == "/Users/me/src")
        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == ["/Users/me/src"])
    }

    @Test func quittingSavesWhereEveryShellIs() {
        store.appear()
        store.perform(.newTab)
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

        store.appear()

        #expect(sessions.startDirectories == [tabID(1, 1): "/Users/me/src"])
    }

    @Test func newTabStartsItsShellWhereTheSelectedTabsShellIs() {
        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.perform(.newTab)

        #expect(store.state.workspaces[0].tabs.map(\.id) == [tabID(1, 1), tabID(1, 2)])
        #expect(sessions.startDirectories == [tabID(1, 2): "/Users/me/src"])
        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == ["/Users/me/src", "/Users/me/src"])
    }

    @Test func newTabFromTheTabStripStartsThereToo() {
        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        // What the "+" in the tab strip sends.
        store.send(.tabs(.newTab, in: 1))

        #expect(sessions.startDirectories == [tabID(1, 2): "/Users/me/src"])
    }

    @Test func newTabFollowsTheSelectedTabNotTheLastOne() {
        store.appear()
        store.perform(.newTab)
        sessions.directories[tabID(1, 1)] = "/Users/me/src"
        sessions.directories[tabID(1, 2)] = "/tmp"
        store.send(.tabs(.tab(tabID(1, 1), .select), in: 1))

        store.perform(.newTab)

        #expect(sessions.startDirectories[tabID(1, 3)] == "/Users/me/src")
    }

    @Test func newTabStartsAtHomeWhenTheSelectedTabsShellCannotTell() {
        store.appear()

        store.perform(.newTab)

        #expect(store.state.workspaces[0].tabs.count == 2)
        #expect(sessions.startDirectories.isEmpty)
    }

    @Test func newWorkspaceStartsInTheSelectedTabsDirectory() {
        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.addWorkspace)

        #expect(store.state.selection == 2)
        #expect(sessions.startDirectories == [tabID(2, 1): "/Users/me/src"])
    }

    @Test func newWorkspaceStartsAtHomeWhenInheritingIsOff() {
        let store = makeStore("workspace-inherit-working-directory", "false")

        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.addWorkspace)

        #expect(store.state.selection == 2)
        #expect(sessions.startDirectories.isEmpty)
    }

    @Test func directoryComesBackInANewStore() {
        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"
        store.send(.appWillQuit)

        let relaunchedSessions = FakeTerminalSessions()
        let relaunched = WorkspacesStore(
            sessions: relaunchedSessions,
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        relaunched.appear()

        #expect(relaunchedSessions.startDirectories == [tabID(1, 1): "/Users/me/src"])
    }

    // MARK: Ghostty settings

    @Test func firstLaunchWithGhosttySettingsOffersToCopyThemOnce() {
        ghostty.hasSettingsToCopy = true

        store.appear()

        #expect(store.isOfferingGhosttyImport)
        #expect(ghostty.calls == [.rememberOffer])
        #expect(!ghostty.isAvailable)
    }

    @Test func launchWithNothingToCopyAsksNothing() {
        store.appear()

        #expect(!store.isOfferingGhosttyImport)
        #expect(ghostty.calls.isEmpty)
    }

    @Test func copyingTheSettingsReadsThemAtOnce() {
        ghostty.hasSettingsToCopy = true
        store.appear()

        let appliedBefore = sessions.calls.count { $0 == .apply(config) }

        store.send(.ghosttyImport(.accepted))

        #expect(ghostty.calls == [.rememberOffer, .copy])
        #expect(!store.isOfferingGhosttyImport)
        #expect(sessions.calls.count { $0 == .apply(config) } == appliedBefore + 1)
    }

    @Test func notNowCopiesNothingAndIsNotAskedAgain() {
        ghostty.hasSettingsToCopy = true
        store.appear()

        // What the alert does when it is dismissed.
        store.isOfferingGhosttyImport = false

        #expect(ghostty.calls == [.rememberOffer])
        #expect(!store.isOfferingGhosttyImport)
        #expect(!ghostty.isAvailable)
    }

    @Test func failedCopyIsShownUntilItIsDismissed() {
        ghostty.hasSettingsToCopy = true
        ghostty.error = .unwritable(reason: "disk full")
        store.appear()

        store.send(.ghosttyImport(.accepted))

        #expect(store.ghosttyImportFailure == "The settings could not be written: disk full")

        store.ghosttyImportFailure = nil

        #expect(store.state.ghosttyImport == .idle)
    }

    // MARK: Remote machines

    @Test func remoteMachinesAreKnownOnceTheWindowHasAppeared() {
        let machines = [RemoteMachine.sample(name: "Playground"), .sample(name: "Build box", isEnabled: false)]

        remotes.list = RemoteMachineList(machines: machines, problems: [.duplicateName("Playground")])

        store.appear()

        #expect(store.state.remotes == RemotesState(machines: machines, problems: [.duplicateName("Playground")]))
        #expect(remotes.loadCount == 1)
    }

    @Test func windowThatAppearsAgainDoesNotReadTheRemoteMachinesAgain() {
        store.appear()
        store.appear()

        #expect(remotes.loadCount == 1)
    }

    @Test func readingTheSettingsAgainReadsTheRemoteMachinesAgain() {
        store.appear()

        remotes.list = RemoteMachineList(machines: [.sample(name: "Attic")])
        store.send(.config(.reloadRequested))

        #expect(store.state.remotes == RemotesState(machines: [.sample(name: "Attic")]))
        #expect(remotes.loadCount == 2)
    }

    @Test func changeOfAppearanceDoesNotReadTheRemoteMachinesAgain() {
        store.appear()
        store.send(.config(.appearanceChanged(isDark: true)))

        #expect(remotes.loadCount == 1)
    }

    @Test func listThatCannotBeReadAtLaunchLeavesNoMachinesAndSaysWhy() {
        remotes.error = .unreadable(reason: "not JSON")

        store.appear()

        #expect(store.state.remotes == RemotesState(failure: "remotes.json could not be read: not JSON"))
        #expect(store.state.workspaces.map(\.id) == [1])
    }

    @Test func listThatCannotBeReadAgainKeepsTheMachinesReadBefore() {
        remotes.list = RemoteMachineList(machines: [.sample(name: "Playground")])
        store.appear()

        remotes.error = .inaccessible(reason: "no permission")
        store.send(.config(.reloadRequested))

        #expect(store.state.remotes == RemotesState(
            machines: [.sample(name: "Playground")],
            failure: "remotes.json could not be opened: no permission"
        ))
    }

    @Test func listThatCanBeReadAgainIsNoFailureAnyMore() {
        remotes.error = .unreadable(reason: "not JSON")
        store.appear()

        remotes.error = nil
        remotes.list = RemoteMachineList(machines: [.sample(name: "Playground")])
        store.send(.config(.reloadRequested))

        #expect(store.state.remotes == RemotesState(machines: [.sample(name: "Playground")]))
    }

    // MARK: Search

    @Test func typingInTheFindBarSearchesTheTerminalAndShowsWhereTheMatchIs() {
        store.appear()
        sessions.searchMatches = SearchMatches(index: 2, total: 14)

        store.perform(.startSearch)
        store.send(.tabs(.search(.textChanged("Error"), in: tabID(1, 1)), in: 1))

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "Error", isCaseSensitive: true, .latest))
        #expect(store.state.workspaces[0].tabs[0].search == TabSearch(text: "Error", matches: SearchMatches(index: 2, total: 14)))
    }

    @Test func searchTextPropertyReadsAndWritesTheSearchOfItsTab() {
        store.appear()
        store.perform(.newTab)
        store.send(.tabs(.search(.start, in: tabID(1, 1)), in: 1))

        store[searchTextOf: tabID(1, 1)] = "error"

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "error", isCaseSensitive: false, .latest))
        #expect(store[searchTextOf: tabID(1, 1)] == "error")

        // The other tab has no find bar, and no tab has no text.
        #expect(store[searchTextOf: tabID(1, 2)] == "")
        #expect(store[searchTextOf: nil] == "")
    }

    @Test func searchTextWrittenForATabWithoutAFindBarChangesNothing() {
        store.appear()

        let before = (store.state, sessions.calls)

        store[searchTextOf: tabID(1, 1)] = "error"
        store[searchTextOf: nil] = "error"

        #expect(store.state == before.0)
        #expect(sessions.calls == before.1)
    }

    @Test func findNextAndPreviousAskTheTerminalAndUpdateTheCounter() {
        store.appear()
        store.perform(.startSearch)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))

        sessions.searchMatches = SearchMatches(index: 3, total: 14)
        store.perform(.navigateSearch(.next))

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "error", isCaseSensitive: false, .next))
        #expect(store.state.workspaces[0].tabs[0].search?.matches == SearchMatches(index: 3, total: 14))

        sessions.searchMatches = SearchMatches(index: 2, total: 14)
        store.perform(.navigateSearch(.previous))

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "error", isCaseSensitive: false, .previous))
        #expect(store.state.workspaces[0].tabs[0].search?.matches == SearchMatches(index: 2, total: 14))
    }

    @Test func hidingTheFindBarClearsTheTerminalsSearchAndGivesItTheKeyboard() {
        store.appear()
        store.perform(.startSearch)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))

        store.perform(.endSearch)

        #expect(sessions.calls.suffix(2) == [.clearSearch(tabID(1, 1)), .focus(tabID(1, 1))])
        #expect(store.state.workspaces[0].tabs[0].search == nil)
    }

    @Test func usingTheSelectionSearchesForWhatIsSelectedInTheTerminal() {
        store.appear()
        sessions.selections[tabID(1, 1)] = "banana"
        sessions.searchMatches = SearchMatches(index: 1, total: 2)

        store.perform(.searchSelection)

        #expect(sessions.calls.last == .search(tabID(1, 1), text: "banana", isCaseSensitive: false, .latest))
        #expect(store.state.workspaces[0].tabs[0].search == TabSearch(text: "banana", matches: SearchMatches(index: 1, total: 2)))
    }

    @Test func usingTheSelectionWithoutOneDoesNothing() {
        store.appear()

        let before = sessions.calls

        store.perform(.searchSelection)

        #expect(sessions.calls == before)
        #expect(store.state.workspaces[0].tabs[0].search == nil)
    }

    @Test func searchStaysWithTheTabItWasOpenedIn() {
        store.appear()
        store.perform(.startSearch)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))
        store.perform(.newTab)

        #expect(store.state.workspaces[0].selectedSearch == nil)

        store.send(.tabs(.tab(tabID(1, 1), .select), in: 1))

        #expect(store.state.workspaces[0].selectedSearch?.text == "error")
    }

    @Test func searchingSchedulesNoSaveOfTheLayout() {
        store.appear()
        layoutSaves.holdsSaves = true

        store.perform(.startSearch)
        store.send(.tabs(.search(.textChanged("error"), in: tabID(1, 1)), in: 1))
        store.perform(.endSearch)

        #expect(!layoutSaves.isPending)
    }

    // MARK: Renaming

    @Test func renamingGoesIntoTheState() {
        store.appear()

        store.send(.workspace(1, .rename("Build server")))
        store.send(.tabs(.tab(tabID(1, 1), .rename("Deploy")), in: 1))

        #expect(store.state.workspaces[0].displayName(following: .tab) == "Build server")
        #expect(store.state.workspaces[0].tabs[0].label == "Deploy")
    }

    @Test func clearScreenCommandClearsTheSelectedTabsTerminal() {
        store.appear()
        store.perform(.newTab)
        store.send(.tabs(.tab(tabID(1, 1), .select), in: 1))

        // What ⌘K sends.
        store.perform(.clearScreen)

        #expect(sessions.cleared == [tabID(1, 1)])
    }

    @Test func contextMenuIsTheSelectedTabsTerminals() {
        store.appear()
        store.perform(.newTab)
        store.send(.tabs(.tab(tabID(1, 1), .select), in: 1))
        store.perform(.showContextMenu)

        #expect(sessions.calls.last == .showContextMenu(tabID(1, 1)))
    }

    /// The menu finds none of them by Option alone.
    @Test func keysOfACommandDoWhatItsMenuItemDoes() {
        store.appear()
        store.send(.config(.loaded(Config(values: ["keybind": ["alt+left=toggle_sidebar", "ctrl+up=close_tab:other", "alt+right=esc:f", "cmd+j=new_tab"]]))))

        #expect(store.perform(KeyStroke(.leftArrow, modifiers: .option)))
        #expect(store.state.isSidebarHidden)

        // There is no other tab: the command would do nothing, and the keys are its own still.
        let before = store.state

        #expect(!store.enabledCommands.contains(.closeOtherTabs))
        #expect(store.perform(KeyStroke(.upArrow, modifiers: .control)))

        // Text, keys that nothing has, and keys with Command, which the menu finds.
        #expect(!store.perform(KeyStroke(.rightArrow, modifiers: .option)))
        #expect(!store.perform(KeyStroke(.downArrow, modifiers: .option)))
        #expect(!store.perform(KeyStroke(.character("j"), modifiers: .command)))
        #expect(store.state == before)
    }

    @Test func focusingTheTerminalFocusesTheSelectedTabsSession() {
        store.appear()
        store.perform(.newTab)

        store.send(.tabs(.focusTerminal, in: 1))

        #expect(sessions.focused == [tabID(1, 2)])
    }

    // MARK: Settings

    /// A store whose config holds one setting, already read as it is at launch.
    private func makeStore(_ key: String, _ value: String) -> WorkspacesStore {
        let store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: .inAppView([key: [value]])),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: false)))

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

        store.appear()
        store.perform(.newTab)
        store.send(.appWillQuit)

        #expect(store.state.workspaces.map(\.title) == ["Workspace 1"])
        #expect(layouts.layout == saved)
        #expect(layouts.saveCount == 0)
    }

    @Test func newTabStartsAtHomeWhenInheritingIsOff() {
        let store = makeStore("tab-inherit-working-directory", "false")

        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.perform(.newTab)

        #expect(store.state.workspaces[0].tabs.count == 2)
        #expect(sessions.startDirectories.isEmpty)
    }

    @Test func directoriesAreNotSavedWhenRestoringThemIsOff() {
        let store = makeStore("tab-restore-working-directory", "false")

        store.appear()
        sessions.directories[tabID(1, 1)] = "/Users/me/src"

        store.send(.appWillQuit)

        #expect(layouts.layout?.workspaces[0].tabs.map(\.directory) == [nil])
    }

    @Test func directoryFoundAfterACommandIsSaved() {
        store.appear()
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
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        store.send(.config(.appearanceChanged(isDark: true)))
        loader.config = Config(values: ["tab-numbering": ["true"]])

        store.send(.config(.reloadRequested))

        #expect(store.state.config.numbersTabs)
        #expect(loader.loadedForDark == [true, true])
        #expect(sessions.appliedConfigs.last == loader.config)
    }

    // MARK: Sidebar

    @Test func sidebarPropertyReadsAndWritesTheState() {
        store.appear()

        // What the split view does when the person hides the sidebar.
        store.isSidebarHidden = true

        #expect(store.state.isSidebarHidden)
        #expect(store.isSidebarHidden)
        #expect(layouts.layout?.isSidebarHidden == true)
    }

    @Test func collapsingAGroupIsKeptAndGivesTheKeyboardBack() {
        store.appear()

        // What the outline does when the person collapses a group.
        store.setExpanded(.section(.thisMac), false)

        #expect(store.state.collapsedSections == [.thisMac])
        #expect(layouts.layout?.isThisMacCollapsed == true)

        // The keyboard is back with the terminal in front.
        #expect(sessions.focused.last == store.state.focusedTab)
        #expect(store.state.focusedTab != nil)
    }

    @Test func togglingTheSidebarIsSavedAndComesBack() {
        store.appear()
        store.send(.toggleSidebar)

        let relaunched = WorkspacesStore(
            sessions: FakeTerminalSessions(),
            configLoader: FixedConfigLoader(config: .inAppView),
            layoutStore: layouts,
            layoutSaves: FakeLayoutSaveSchedule(),
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: FakeSoundPlayer(),
            closeQuestions: FakeCloseQuestions(),
            app: FakeAppTermination(),
            ghosttyImporter: FakeGhosttyConfigImporter(),
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        relaunched.appear()

        #expect(relaunched.state.isSidebarHidden)
    }

    @Test func commandFromTheMenuSelectsATabOfTheSelectedWorkspace() {
        store.appear()
        store.perform(.newTab)
        store.perform(.newTab)

        // What ⌘1 sends.
        store.perform(.goToTab(1))

        #expect(store.state.selectedWorkspace?.selectedTab == tabID(1, 1))
    }

    // MARK: One action at a time

    @Test func everythingAnActionSetsOffIsDoneWhenSendReturns() {
        ghostty.hasSettingsToCopy = true

        // One action, whose effects send three more: the layout that was read, the first
        // workspace's shell, and whether Ghostty has settings to offer.
        store.appear()

        #expect(store.state.layoutPhase == .loaded)
        #expect(sessions.running == [tabID(1, 1)])
        #expect(store.state.ghosttyImport == .offered)
    }

    @Test func quittingHasSavedTheLayoutWhenSendReturns() {
        store.appear()
        store.perform(.newTab)

        // The app is gone right after this returns: asking where the shells are, the
        // answer and the save all have to be done by then.
        store.send(.appWillQuit)

        #expect(layouts.layout == store.state.layout)
        #expect(store.state.layoutPhase == .closed)
    }

    @Test func actionAnEffectSendsIsTakenAfterTheEffectsItIsOneOf() {
        let probe = ProbingGhosttyImporter()

        let store = WorkspacesStore(
            sessions: sessions,
            configLoader: FixedConfigLoader(config: config),
            layoutStore: layouts,
            layoutSaves: layoutSaves,
            recentDirectories: InMemoryRecentDirectoriesStore(),
            presence: FakeUserPresence(),
            sounds: sounds,
            closeQuestions: questions,
            app: app,
            ghosttyImporter: probe,
            claudeSkillInstaller: FakeClaudeSkillInstaller(),
            zuttoHome: nil,
            claudeSessions: FakeClaudeSessionListing(),
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            searchDelay: nil
        )

        probe.whenAsked = {
            store.state.workspaces.count
        }

        // The window asks for two things: the layout, whose answer adds the first
        // workspace, and then whether Ghostty has settings.
        store.appear()

        // When Ghostty was asked, the answer about the layout had not been taken yet.
        #expect(probe.workspacesWhenAsked == [0])
        #expect(store.state.workspaces.count == 1)
    }

    // MARK: Telling the views

    @Test func actionThatChangesTheStateTellsWhoReadsIt() {
        store.appear()

        let wasTold = isToldOfChange(to: store.state) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        #expect(wasTold)
    }

    @Test func actionThatChangesNothingTellsNobody() {
        store.appear()
        sessions.onEvent(tabID(1, 1), .titleChanged("vim"))

        // A program that reports the title it already has, as Claude Code does many times.
        let wasTold = isToldOfChange(to: store.state) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        #expect(!wasTold)
    }

    @Test func reportFromATabInAnotherWorkspaceTellsTheSidebarAndNotTheWorkspaceInFront() {
        store.appear()
        store.send(.addWorkspace)

        let toldSelectedWorkspace = isToldOfChange(to: store.selectedWorkspace) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        let toldWorkspaces = isToldOfChange(to: store.workspaces) {
            sessions.onEvent(tabID(1, 1), .titleChanged("emacs"))
        }

        #expect(!toldSelectedWorkspace)
        #expect(toldWorkspaces)
    }

    @Test func reportFromATabInTheWorkspaceInFrontTellsWhoReadsThatWorkspace() {
        store.appear()

        let wasTold = isToldOfChange(to: store.selectedWorkspace) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        #expect(wasTold)
        #expect(store.selectedWorkspace?.tabs[0].title == "vim")
    }

    @Test func reportFromATabTellsNeitherTheMenuNorWhoReadsTheSettings() {
        store.appear()

        let toldMenu = isToldOfChange(to: store.enabledCommands) {
            sessions.onEvent(tabID(1, 1), .titleChanged("vim"))
        }

        let toldSettings = isToldOfChange(to: store.config) {
            sessions.onEvent(tabID(1, 1), .titleChanged("emacs"))
        }

        #expect(!toldMenu)
        #expect(!toldSettings)
    }

    @Test func menuIsToldWhenACommandStartsToDoSomething() {
        store.appear()

        #expect(!store.enabledCommands.contains(.nextTab))

        // With a second tab there is a next tab to select.
        let wasTold = isToldOfChange(to: store.enabledCommands) {
            store.perform(.newTab)
        }

        #expect(wasTold)
        #expect(store.enabledCommands.contains(.nextTab))
    }

    @Test func eachPartTheViewsReadIsToldOfItsOwnChange() {
        store.appear()
        store.send(.addWorkspace)

        let toldSelection = isToldOfChange(to: store.sidebarSelection) {
            store.send(.selectWorkspace(1))
        }

        let toldSidebar = isToldOfChange(to: store.isSidebarHidden) {
            store.send(.toggleSidebar)
        }

        let toldRows = isToldOfChange(to: store.sidebarNodes) {
            store.send(.workspace(1, .rename("Work")))
        }

        let toldSettings = isToldOfChange(to: store.config) {
            store.send(.config(.loaded(Config(values: ["font-size": ["20"]]))))
        }

        let toldTabStrip = isToldOfChange(to: store.tabStrip) {
            store.send(.config(.loaded(Config(values: ["window-show-tab-bar": ["always"]]))))
        }

        #expect(toldSelection)
        #expect(toldSidebar)
        #expect(toldRows)
        #expect(toldSettings)
        #expect(toldTabStrip)
    }

    @Test func partsTheViewsReadAreWhatTheStateSays() {
        store.appear()
        store.send(.addWorkspace)
        store.perform(.newTab)

        #expect(store.workspaces == store.state.workspaces)
        #expect(store.selectedWorkspace == store.state.selectedWorkspace)
        #expect(store.config == store.state.config)
        #expect(store.tabStrip == store.state.tabStrip)
        #expect(store.enabledCommands == store.state.enabledCommands)
        #expect(store.sidebarSelection == store.state.selection.map(SidebarRowID.workspace))
        #expect(store.sidebarNodes == store.state.sidebarNodes)
        #expect(store.isSidebarHidden == store.state.isSidebarHidden)
    }

    // MARK: Selection

    @Test func selectionPropertyReadsAndWritesTheState() {
        store.appear()
        store.send(.addWorkspace)

        store.sidebarSelection = .workspace(1)

        #expect(store.state.selection == 1)
        #expect(store.sidebarSelection == .workspace(1))

        // No row but a workspace's is ever selected.
        store.sidebarSelection = .section(.thisMac)
        store.sidebarSelection = nil

        #expect(store.state.selection == 1)
    }
}

/// A config loader whose answer a test can change between loads, as editing the file does.
@MainActor
private final class ChangingConfigLoader: ConfigLoading {
    var config = Config.inAppView

    /// The appearance each load was asked for, in order.
    private(set) var loadedForDark: [Bool] = []

    func load(isDark: Bool) -> Config {
        loadedForDark.append(isDark)

        return config
    }

    func openForEditing() async throws(ConfigFileError) {}

    func fileToEdit() throws(ConfigFileError) -> URL {
        URL(filePath: "/tmp/zutto-changing-config/config")
    }

    func edit(_ edits: [ConfigEdit]) throws(ConfigFileError) {}

    func themeNames() -> [String] {
        []
    }
}

/// A Ghostty importer that tells what the window looked like at the moment it was asked.
@MainActor
private final class ProbingGhosttyImporter: GhosttyConfigImporting {
    /// Counts the window's workspaces. The test sets it once it has the store.
    var whenAsked: () -> Int = { 0 }

    /// How many workspaces the window had each time the importer was asked.
    private(set) var workspacesWhenAsked: [Int] = []

    var isAvailable: Bool {
        workspacesWhenAsked.append(whenAsked())

        return false
    }

    func rememberOffer() {}

    func copy() throws(GhosttyImportError) -> GhosttyImportSummary {
        GhosttyImportSummary()
    }
}
