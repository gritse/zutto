//
//  WorkspacesSettingsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What the settings of the config do to the workspaces reducer: keeping the layout,
/// restoring and inheriting directories, and reading the config again.
struct WorkspacesSettingsTests {
    private func config(_ key: String, _ value: String) -> Config {
        Config(values: [key: [value]])
    }

    /// One workspace with one tab in `/Users/me/src`, with the layout brought back and saving.
    private func makeState(config: Config = Config()) -> WorkspacesState {
        var state = WorkspacesState()

        state.config = config

        let layout = SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 1,
                    tabs: [SavedTab(number: 1, directory: "/Users/me/src")],
                    selectedTab: 1,
                    createdTabCount: 1
                ),
            ],
            selection: 1,
            createdCount: 1
        )

        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        return state
    }

    // MARK: window-save-state

    @Test func windowWithLayoutKeepingOffStartsFreshWithoutReadingAnything() {
        var state = WorkspacesState()

        state.config = .inAppView(["window-save-state": ["never"]])

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state.layoutPhase == .off)
        #expect(state.workspaces.map(\.id) == [1])
        #expect(effects == [.remotes(.load), .tabs(.startSession(tabID(1, 1), .direct)), .ghosttyImport(.check), .claudeSkill(.checkAtLaunch), .daemon(.cleanUp(keepsLoginJob: false)), .recentDirectories(.load), .presence(.watch)])
    }

    @Test func windowWithLayoutKeepingOffThatAppearsAgainReadsNothing() {
        var state = WorkspacesState()

        state.config = .inAppView(["window-save-state": ["never"]])
        workspacesReduce(state: &state, action: .windowAppeared)

        expect(.windowAppeared, on: &state)
    }

    @Test func changeIsNotSavedWhileLayoutKeepingIsOff() {
        var state = makeState()

        state.layoutPhase = .off

        let effects = workspacesReduce(state: &state, action: .workspace(1, .rename("Notes")))

        #expect(effects.isEmpty)
    }

    @Test func quittingWhileLayoutKeepingIsOffSavesNothing() {
        var state = makeState()

        state.layoutPhase = .off

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(state.layoutPhase == .closed)
        #expect(effects == [.remotes(.disconnectAll)])
    }

    @Test func turningLayoutKeepingOffStopsTheSaving() {
        var state = makeState()
        let never = config("window-save-state", "never")

        let effects = workspacesReduce(state: &state, action: .config(.loaded(never)))

        #expect(state.layoutPhase == .off)
        #expect(effects == [.config(.apply(never)), .updates(.apply(UpdateSettings()))])
    }

    @Test func turningLayoutKeepingOnStartsTheSaving() {
        var state = makeState(config: config("window-save-state", "never"))

        state.layoutPhase = .off

        workspacesReduce(state: &state, action: .config(.loaded(Config())))

        #expect(state.layoutPhase == .loaded)
    }

    @Test(arguments: [LayoutPhase.idle, .suspended(message: "newer"), .closing, .closed])
    func settingChangesNothingBeforeTheWindowAppearsOrWhileQuitting(phase: LayoutPhase) {
        var state = makeState()

        state.layoutPhase = phase

        workspacesReduce(state: &state, action: .config(.loaded(config("window-save-state", "never"))))

        #expect(state.layoutPhase == phase)
    }

    // MARK: tab-restore-working-directory

    @Test func savedDirectoriesAreLeftOutWhenRestoringThemIsOff() {
        let state = makeState(config: config("tab-restore-working-directory", "false"))

        #expect(state.workspaces[0].tabs[0].directory == nil)
    }

    @Test func layoutHoldsNoDirectoriesWhenRestoringThemIsOff() {
        var state = makeState()

        #expect(state.layout.workspaces[0].tabs[0].directory == "/Users/me/src")

        state.config = config("tab-restore-working-directory", "false")

        // The tab still knows where its shell is, for its label and for new tabs.
        #expect(state.workspaces[0].tabs[0].directory == "/Users/me/src")
        #expect(state.layout.workspaces[0].tabs[0].directory == nil)
    }

    // MARK: tab-restore-claude-code-session

    private static let session = ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317", configFolder: "/Users/me/.claude-work")

    /// A layout whose one tab was saved with a Claude Code session, brought back with
    /// the given config.
    private func restoreSession(config: Config) -> (state: WorkspacesState, effects: [WorkspacesEffect]) {
        var state = WorkspacesState()

        state.config = config

        let tab = SavedTab(number: 1, claude: Self.session.saved)
        let layout = SavedLayout(
            workspaces: [SavedWorkspace(id: 1, tabs: [tab], selectedTab: 1, createdTabCount: 1)],
            selection: 1,
            createdCount: 1
        )

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        return (state, effects)
    }

    @Test func savedSessionIsLeftOutAndNotResumedWhenBringingSessionsBackIsOff() {
        let restored = restoreSession(config: config("tab-restore-claude-code-session", "false"))

        #expect(restored.state.workspaces[0].tabs[0].claudeSession == nil)
        #expect(restored.effects == [.tabs(.startSession(tabID(1, 1), .direct))])
    }

    @Test func layoutHoldsNoSessionWhenBringingSessionsBackIsOff() {
        var state = restoreSession(config: Config()).state

        let saved = SavedClaudeSession(id: Self.session.id, configFolder: "/Users/me/.claude-work")

        #expect(state.layout.workspaces[0].tabs[0].claude == saved)

        state.config = config("tab-restore-claude-code-session", "false")

        #expect(state.layout.workspaces[0].tabs[0].claude == nil)
    }

    /// With the setting off Claude Code is never run to ask for its sessions.
    @Test(arguments: [ProgramActivity.idle, .working, .done])
    func noSessionIsAskedForWhenBringingSessionsBackIsOff(activity: ProgramActivity) {
        var state = makeState(config: config("tab-restore-claude-code-session", "false"))

        expect(
            .tabs(.terminal(tabID(1, 1), .programStatusChanged(.claudeCode(activity))), in: 1),
            on: &state
        ) {
            $0.workspaces[0].tabs[0].status = .claudeCode(activity)

            // The tab is the one in front, so that its program finished is seen at once.
            $0.workspaces[0].tabs[0].outcomeWasSeen = activity == .done
        }
    }

    @Test func sessionFoundAfterTheSettingWasTurnedOffIsNotKept() {
        var state = makeState(config: config("tab-restore-claude-code-session", "false"))

        state.workspaces[0].tabs[0].status = .claudeCode()

        expect(.tabs(.claudeSessionFound(tabID(1, 1), Self.session), in: 1), on: &state)
    }

    @Test func turningTheSettingOffForgetsTheSessionAtTheNextReport() {
        var state = restoreSession(config: Config()).state

        state.config = config("tab-restore-claude-code-session", "false")

        expect(.tabs(.terminal(tabID(1, 1), .programStatusChanged(.claudeCode())), in: 1), on: &state) {
            $0.workspaces[0].tabs[0].status = .claudeCode()
            $0.workspaces[0].tabs[0].claudeSession = nil
        }
    }

    @Test func answerAboutASessionEntersNothingAfterTheSettingWasTurnedOff() {
        var state = restoreSession(config: Config()).state

        state.config = config("tab-restore-claude-code-session", "false")

        expect(.tabs(.claudeSessionChecked(tabID(1, 1), canResume: true), in: 1), on: &state)
    }

    // MARK: tab-inherit-working-directory

    @Test func newTabStartsAtHomeAtOnceWhenInheritingIsOff() {
        var state = makeState(config: config("tab-inherit-working-directory", "false"))

        let effects = workspacesReduce(state: &state, command: .newTab)

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 1), tabID(1, 2)])
        #expect(state.workspaces[0].tabs[1].directory == nil)
        #expect(effects.first == .tabs(.startSession(tabID(1, 2), .direct)))
    }

    @Test func newTabAsksForTheDirectoryWhenInheritingIsOn() {
        var state = makeState()

        let effects = workspacesReduce(state: &state, command: .newTab)

        #expect(effects == [.tabs(.checkDirectoryForNewTab(tabID(1, 1)))])
    }

    // MARK: Directory after a command

    @Test func directoryFoundAfterACommandGoesIntoTheStateAndStartsASave() {
        var state = makeState()

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .commandEntered(directory: "/tmp")), in: 1))

        #expect(state.workspaces[0].tabs[0].directory == "/tmp")
        #expect(effects == [.layout(.scheduleSave)])
    }

    @Test func sameDirectoryAfterACommandStartsNoSave() {
        var state = makeState()

        let effects = workspacesReduce(
            state: &state,
            action: .tabs(.terminal(tabID(1, 1), .commandEntered(directory: "/Users/me/src")), in: 1)
        )

        #expect(effects.isEmpty)
    }

    @Test func directoryFoundAfterACommandIsNotSavedWhenRestoringDirectoriesIsOff() {
        var state = makeState()

        state.config = config("tab-restore-working-directory", "false")

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .commandEntered(directory: "/tmp")), in: 1))

        #expect(state.workspaces[0].tabs[0].directory == "/tmp")
        #expect(effects.isEmpty)
    }

    // MARK: window-show-tab-bar

    @Test(arguments: [
        ("always", 1, true),
        ("auto", 1, false),
        ("auto", 2, true),
        ("never", 2, false),
    ])
    func selectedWorkspaceShowsItsTabStripAsTheSettingSays(value: String, tabCount: Int, expected: Bool) {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: Array(1...tabCount), selected: 1)
        state.config = config("window-show-tab-bar", value)

        #expect(state.showsTabStrip == expected)
    }

    @Test func tabStripDoesNotShowWithoutASelectedWorkspace() {
        #expect(!WorkspacesState.sample(ids: [1], selection: nil).showsTabStrip)
    }

    // MARK: Reading the config again

    @Test func appearanceChangeIsRemembered() {
        var state = WorkspacesState()

        workspacesReduce(state: &state, action: .config(.appearanceChanged(isDark: true)))

        #expect(state.isDark)
    }

    @Test(arguments: [true, false])
    func reloadingReadsTheSettingsOfTheCurrentAppearanceAndTheRemoteMachines(isDark: Bool) {
        var state = makeState()

        state.isDark = isDark

        expect(.config(.reloadRequested), on: &state, effects: [.config(.load(isDark: isDark)), .remotes(.load)])
    }

    @Test func settingsThatWereReadDoNotHaveTheRemoteMachinesReadAgain() {
        var state = makeState()
        let loaded = config("font-size", "18")

        expect(.config(.loaded(loaded)), on: &state, effects: [.config(.apply(loaded)), .updates(.apply(UpdateSettings()))]) {
            $0.config = loaded
            $0.updates.told = UpdateSettings()
        }
    }
}
