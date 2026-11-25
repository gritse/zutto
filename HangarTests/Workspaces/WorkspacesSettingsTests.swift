//
//  WorkspacesSettingsTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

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

        workspacesReduce(state: &state, action: .layoutLoaded(layout))

        return state
    }

    // MARK: window-save-state

    @Test func windowWithLayoutKeepingOffStartsFreshWithoutReadingAnything() {
        var state = WorkspacesState()

        state.config = config("window-save-state", "never")

        let effects = workspacesReduce(state: &state, action: .windowAppeared)

        #expect(state.layoutPhase == .off)
        #expect(state.workspaces.map(\.id) == [1])
        #expect(effects == [.tabs(.startSession(tabID(1, 1)))])
    }

    @Test func changeIsNotSavedWhileLayoutKeepingIsOff() {
        var state = makeState()

        state.layoutPhase = .off

        let effects = workspacesReduce(state: &state, action: .renameWorkspace(1, "Notes"))

        #expect(effects.isEmpty)
    }

    @Test func quittingWhileLayoutKeepingIsOffSavesNothing() {
        var state = makeState()

        state.layoutPhase = .off

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(state.layoutPhase == .closed)
        #expect(effects.isEmpty)
    }

    @Test func turningLayoutKeepingOffStopsTheSaving() {
        var state = makeState()
        let never = config("window-save-state", "never")

        let effects = workspacesReduce(state: &state, action: .configLoaded(never))

        #expect(state.layoutPhase == .off)
        #expect(effects == [.applyConfig(never)])
    }

    @Test func turningLayoutKeepingOnStartsTheSaving() {
        var state = makeState(config: config("window-save-state", "never"))

        state.layoutPhase = .off

        workspacesReduce(state: &state, action: .configLoaded(Config()))

        #expect(state.layoutPhase == .loaded)
    }

    @Test(arguments: [LayoutPhase.idle, .suspended(message: "newer"), .closing, .closed])
    func settingChangesNothingBeforeTheWindowAppearsOrWhileQuitting(phase: LayoutPhase) {
        var state = makeState()

        state.layoutPhase = phase

        workspacesReduce(state: &state, action: .configLoaded(config("window-save-state", "never")))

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

    // MARK: tab-inherit-working-directory

    @Test func newTabStartsAtHomeAtOnceWhenInheritingIsOff() {
        var state = makeState(config: config("tab-inherit-working-directory", "false"))

        let effects = workspacesReduce(state: &state, action: .newTab)

        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 1), tabID(1, 2)])
        #expect(state.workspaces[0].tabs[1].directory == nil)
        #expect(effects.first == .tabs(.startSession(tabID(1, 2))))
    }

    @Test func newTabAsksForTheDirectoryWhenInheritingIsOn() {
        var state = makeState()

        let effects = workspacesReduce(state: &state, action: .newTab)

        #expect(effects == [.tabs(.checkDirectoryForNewTab(tabID(1, 1)))])
    }

    // MARK: Directory after a command

    @Test func directoryFoundAfterACommandGoesIntoTheStateAndStartsASave() {
        var state = makeState()

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .directoryChanged("/tmp")), in: 1))

        #expect(state.workspaces[0].tabs[0].directory == "/tmp")
        #expect(effects == [.checkDirectories([tabID(1, 1)])])
    }

    @Test func sameDirectoryAfterACommandStartsNoSave() {
        var state = makeState()

        let effects = workspacesReduce(
            state: &state,
            action: .tabs(.terminal(tabID(1, 1), .directoryChanged("/Users/me/src")), in: 1)
        )

        #expect(effects.isEmpty)
    }

    @Test func directoryFoundAfterACommandIsNotSavedWhenRestoringDirectoriesIsOff() {
        var state = makeState()

        state.config = config("tab-restore-working-directory", "false")

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 1), .directoryChanged("/tmp")), in: 1))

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

        workspacesReduce(state: &state, action: .appearanceChanged(isDark: true))

        #expect(state.isDark)
    }

    @Test(arguments: [true, false])
    func reloadingReadsTheSettingsOfTheCurrentAppearance(isDark: Bool) {
        var state = makeState()

        state.isDark = isDark

        let before = state
        let effects = workspacesReduce(state: &state, action: .reloadConfig)

        #expect(state == before)
        #expect(effects == [.loadConfig(isDark: isDark)])
    }
}
