//
//  WorkspacesSessionsTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay

/// A tab that runs in a session, which outlives the app: what the tab keeps of it,
/// how it finds the session again at the next launch, what it takes from it, what
/// happens when the session is gone, and what quitting does to it.
struct WorkspacesSessionsTests {
    private static let first = SessionID(build: .debug, uuid: UUID(uuidString: "11111111-2222-3333-4444-555555555555")!)
    private static let second = SessionID(build: .release, uuid: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!)

    private static let relayed = Config(values: ["experimental-relay": ["true"]])

    /// One workspace with three tabs, as a launch left it: the first ran in a session
    /// and had Claude Code in it, the second ran in a session, and the third ran its
    /// own shell. The third is selected.
    private func makeLayout() -> SavedLayout {
        SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 1,
                    tabs: [
                        SavedTab(number: 1, directory: "/work", claude: SavedClaudeSession(id: "abc"), session: Self.first.saved),
                        SavedTab(number: 2, session: Self.second.saved),
                        SavedTab(number: 3),
                    ],
                    selectedTab: 3,
                    createdTabCount: 3
                ),
            ],
            selection: 1,
            createdCount: 1
        )
    }

    /// The state after `makeLayout()` was brought back, with these settings.
    private func makeRestoredState(config: Config = Config()) -> WorkspacesState {
        var state = WorkspacesState()

        state.config = config

        workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        return state
    }

    /// A window with one workspace and one tab in it.
    private func makeWindow() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1], selected: 1)

        return state
    }

    private func report(_ event: TerminalEvent, from tab: WorkspaceTab.ID) -> WorkspacesAction {
        .tabs(.terminal(tab, event), in: tab.workspace)
    }

    // MARK: What a tab keeps

    /// The session a tab runs in is kept between launches, so a tab that got one
    /// asks for a save.
    @Test func sessionThatWasStartedIsKeptWithTheTabAndSaved() {
        var state = makeWindow()

        state.workspaces[0].tabs[0].relay = TabRelay()
        state.layoutPhase = .loaded

        expect(report(.sessionStarted(Self.first), from: tabID(1, 1)), on: &state, effects: [.layout(.scheduleSave)]) {
            $0.workspaces[0].tabs[0].relay = TabRelay(session: Self.first)
        }

        #expect(state.layout.workspaces[0].tabs[0].session == SavedSession(id: "11111111-2222-3333-4444-555555555555", folder: "hangar-debug"))
    }

    @Test func tabThatRunsItsOwnShellKeepsNoSession() {
        var state = makeWindow()

        expect(report(.sessionStarted(Self.first), from: tabID(1, 1)), on: &state)

        #expect(state.layout.workspaces[0].tabs[0].session == nil)
    }

    /// A session still runs whatever the settings say about what a tab brings back,
    /// and without it in the layout nobody would find it again.
    @Test func sessionIsSavedWhateverTheRestoreSettingsSay() {
        var state = makeWindow()

        state.config = Config(values: ["tab-restore-working-directory": ["false"], "tab-restore-claude-code-session": ["false"]])
        state.workspaces[0].tabs[0].relay = TabRelay(session: Self.second)

        #expect(state.layout.workspaces[0].tabs[0].session == SavedSession(id: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", folder: "hangar"))
    }

    @Test func savedSessionIsReadBackAsTheSameSession() {
        #expect(SessionID(saved: Self.first.saved) == Self.first)
        #expect(SessionID(saved: Self.second.saved) == Self.second)
    }

    /// A session that cannot be read is no session: the tab comes back without one.
    @Test(arguments: [
        SavedSession(id: "not-a-uuid", folder: "hangar"),
        SavedSession(id: "11111111-2222-3333-4444-555555555555", folder: "elsewhere"),
        SavedSession(id: "11111111-2222-3333-4444-555555555555", folder: "hangar-tests"),
        SavedSession(id: "", folder: ""),
    ])
    func savedSessionThatCannotBeReadIsNone(saved: SavedSession) {
        #expect(SessionID(saved: saved) == nil)
    }

    @Test func buildIsReadFromTheAppsIdentifierAndFromAFoldersName() {
        #expect(SessionBuild(bundleIdentifier: "com.secfolder.Hangar") == .release)
        #expect(SessionBuild(bundleIdentifier: "com.secfolder.Hangar.debug") == .debug)
        #expect(SessionBuild(bundleIdentifier: nil) == .release)
        #expect(SessionBuild.allCases.map(\.folder) == ["hangar", "hangar-debug", "hangar-tests"])
        #expect(SessionBuild(folder: "hangar-debug") == .debug)
        #expect(SessionBuild(folder: "hangar-sessions") == nil)
    }

    // MARK: Coming back

    /// A tab that was saved with its session connects to it again, and nothing is
    /// started or resumed for it: whatever ran there runs there still. A tab without
    /// one gets a fresh shell, as before.
    @Test func restoredTabWithASessionFindsItAgainAndStartsNothing() {
        var state = WorkspacesState()

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(effects == [
            .daemon(.check),
            .tabs(.rejoinSession(tabID(1, 1), Self.first)),
            .tabs(.rejoinSession(tabID(1, 2), Self.second)),
            .tabs(.startSession(tabID(1, 3), .direct)),
        ])
        #expect(state.workspaces[0].tabs.map(\.relay) == [
            TabRelay(session: Self.first, phase: .rejoining),
            TabRelay(session: Self.second, phase: .rejoining),
            nil,
        ])
        #expect(state.workspaces[0].tabs[0].claudeSession == ClaudeSession(id: "abc"))
    }

    // MARK: The daemon, for a layout that brings sessions

    /// With the setting off, a window knows of no session on this Mac when it
    /// appears, and looks at nothing then. A saved layout whose tabs ran in sessions
    /// makes it one that has to do with them: the daemon is looked at once the
    /// layout is back, before anything else of it is done.
    @Test func layoutThatBringsTheWindowsOnlySessionsHasTheDaemonLookedAt() {
        var state = WorkspacesState()

        #expect(workspacesReduce(state: &state, action: .windowAppeared) == [.remotes(.load), .layout(.load), .ghosttyImport(.check), .daemon(.cleanUp)])

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(effects.first == .daemon(.check))
        #expect(effects.filter { $0 == .daemon(.check) }.count == 1)
    }

    /// A window that uses sessions by its settings looked when it appeared: the
    /// layout's coming back is no reason to look again.
    @Test func layoutOfAWindowThatLookedWhenItAppearedHasNothingLookedAtAgain() {
        var state = WorkspacesState()

        state.config = Config(values: ["experimental-relay": ["true"]])

        #expect(workspacesReduce(state: &state, action: .windowAppeared).contains(.daemon(.check)))

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(makeLayout())))

        #expect(!effects.contains(.daemon(.check)))
    }

    /// A layout with no session on this Mac leaves the window as one that has
    /// nothing to do with them, and nothing is asked of the system: not with tabs
    /// on the old view alone, and not with nothing saved.
    @Test func layoutWithoutSessionsHereHasNothingLookedAt() {
        var plain = WorkspacesState()
        var empty = WorkspacesState()
        let layout = SavedLayout(
            workspaces: [SavedWorkspace(id: 1, tabs: [SavedTab(number: 1, directory: "/work")], selectedTab: 1, createdTabCount: 1)],
            selection: 1,
            createdCount: 1
        )

        #expect(!workspacesReduce(state: &plain, action: .layout(.loaded(layout))).contains(.daemon(.check)))
        #expect(!workspacesReduce(state: &empty, action: .layout(.loaded(nil))).contains(.daemon(.check)))
    }

    /// Once the window has to do with sessions, what else the layout does, as its
    /// saving, looks at nothing.
    @Test func savingTheLayoutOfAWindowWithSessionsLooksAtNothing() {
        var state = makeRestoredState()

        #expect(!workspacesReduce(state: &state, action: .layout(.saveDue)).contains(.daemon(.check)))
    }

    /// The session runs, so the tab is on the relay whatever the setting says now. A
    /// tab without a session runs its own shell: with the setting this Mac's tabs are
    /// the catalog's (0.6), and none is put behind the per-build socket's `start`.
    @Test(arguments: [true, false])
    func aTabWithoutASessionRunsItsOwnShellWhateverTheSetting(usesRelay: Bool) {
        let state = makeRestoredState(config: usesRelay ? Self.relayed : Config())

        #expect(state.workspaces[0].tabs.map(\.shellKind) == [.relayed, .relayed, .direct])
    }

    @Test func tabWithASessionThatCannotBeReadComesBackWithAFreshShell() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[0].tabs[1].session = SavedSession(id: "garbled", folder: "hangar")

        let effects = workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(effects.contains(.tabs(.startSession(tabID(1, 2), .direct))))
        #expect(state.workspaces[0].tabs[1].relay == nil)
    }

    @Test func restoringTheLayoutOfAStateWithSessionsGivesTheSameLayout() {
        #expect(makeRestoredState().layout == makeLayout())
    }

    // MARK: A session that is still there

    /// The session paints the tab, and the tab takes what the session kept: the title
    /// and what the program reports. Claude Code that still runs there is asked for
    /// its session, and nothing is resumed.
    @Test func tabThatFindsItsSessionTakesTheTitleAndTheStatusItsSessionKept() {
        var state = makeRestoredState()

        expect(
            report(.attached(title: "claude", status: .claudeCode(.working)), from: tabID(1, 1)),
            on: &state,
            effects: [.tabs(.findClaudeSession(tabID(1, 1), known: ClaudeSession(id: "abc")))]
        ) {
            $0.workspaces[0].tabs[0].relay = TabRelay(session: Self.first, phase: .attached, viewCount: 2)
            $0.workspaces[0].tabs[0].title = "claude"
            $0.workspaces[0].tabs[0].status = .claudeCode(.working)
        }
    }

    /// Claude Code was left while the app was closed, or never ran in the session:
    /// the session the tab was saved with is forgotten, which the layout is saved
    /// for, and nothing is typed.
    @Test func tabWhoseSessionRunsNoClaudeCodeForgetsTheSavedOne() {
        var state = makeRestoredState()

        expect(report(.attached(title: nil, status: nil), from: tabID(1, 1)), on: &state, effects: [.layout(.scheduleSave)]) {
            $0.workspaces[0].tabs[0].relay = TabRelay(session: Self.first, phase: .attached, viewCount: 2)
            $0.workspaces[0].tabs[0].claudeSession = nil
        }
    }

    @Test func blankTitleOfASessionLeavesTheTabWithoutOne() {
        var state = makeRestoredState()

        expect(report(.attached(title: "  ", status: nil), from: tabID(1, 2)), on: &state) {
            $0.workspaces[0].tabs[1].relay = TabRelay(session: Self.second, phase: .attached, viewCount: 2)
        }
    }

    /// What a program did while the app was closed marks the tab as if the app had
    /// been open, and a launch makes no sound for it.
    @Test(arguments: [(ProgramActivity.done, Attention.finished), (.failed, .failed), (.blocked, .needsInput)])
    func programThatStoppedWhileTheAppWasClosedMarksItsTabInSilence(activity: ProgramActivity, attention: Attention) {
        var state = makeRestoredState()

        expect(
            report(.attached(title: nil, status: .claudeCode(activity)), from: tabID(1, 1)),
            on: &state,
            effects: [.tabs(.findClaudeSession(tabID(1, 1), known: ClaudeSession(id: "abc")))]
        ) {
            $0.workspaces[0].tabs[0].relay = TabRelay(session: Self.first, phase: .attached, viewCount: 2)
            $0.workspaces[0].tabs[0].status = .claudeCode(activity)
        }

        #expect(state.workspaces[0].tabs[0].attention == attention)
    }

    /// The same report from a tab that was open all along is heard: only what a tab
    /// learns when it comes back is not.
    @Test func sameReportFromATabThatWasOpenIsHeard() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: report(.attached(title: nil, status: nil), from: tabID(1, 1)))

        let effects = workspacesReduce(
            state: &state,
            action: report(.programStatusChanged(.claudeCode(.blocked)), from: tabID(1, 1))
        )

        #expect(effects.contains(.playSound(.bundled("attention-needs-input"), for: tabID(1, 1))))
    }

    // MARK: What the person had seen before the app was quit

    /// The person looked at a tab whose program had finished, and quit. The next
    /// launch finds the program where they saw it: that is no news, and the tab is
    /// not marked again, however often the app is quit and launched.
    @Test(arguments: [ProgramActivity.done, .failed])
    func programThatIsWhereThePersonSawItDoesNotMarkItsTabAgain(activity: ProgramActivity) {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[0].tabs[0].session?.seen = activity.savedOutcome
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.workspaces[0].tabs[0].relay?.outcomeSeenBefore == activity)

        workspacesReduce(state: &state, action: report(.attached(title: nil, status: .claudeCode(activity)), from: tabID(1, 1)))

        #expect(state.workspaces[0].tabs[0].attention == nil)
        #expect(state.workspaces[0].tabs[0].outcomeWasSeen)
        #expect(state.workspaces[0].tabs[0].relay?.outcomeSeenBefore == nil)

        // And it is saved as seen again, for the launch after this one.
        #expect(state.layout.workspaces[0].tabs[0].session?.seen == activity.savedOutcome)
    }

    /// The program came to something else while the app was closed: it had
    /// finished, the person had seen that, and now it has failed, or the other way
    /// round. That is news.
    @Test(arguments: [(ProgramActivity.done, ProgramActivity.failed, Attention.failed), (.failed, .done, .finished)])
    func programThatCameToSomethingElseSinceMarksItsTab(seen: ProgramActivity, now: ProgramActivity, attention: Attention) {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[0].tabs[0].session?.seen = seen.savedOutcome
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))
        workspacesReduce(state: &state, action: report(.attached(title: nil, status: .claudeCode(now)), from: tabID(1, 1)))

        #expect(state.workspaces[0].tabs[0].attention == attention)
        #expect(!state.workspaces[0].tabs[0].outcomeWasSeen)
        #expect(state.layout.workspaces[0].tabs[0].session?.seen == nil)
    }

    /// The outcome the person has seen is kept with the tab's session, and only
    /// that: a program at work, one that waits for input, and an outcome nobody has
    /// looked at are not.
    @Test func outcomeThePersonHasSeenIsSavedWithTheTabsSession() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: report(.attached(title: nil, status: .claudeCode(.working)), from: tabID(1, 1)))

        #expect(state.layout.workspaces[0].tabs[0].session?.seen == nil)

        // Tab 3 is in front: tab 1 finishes unseen.
        workspacesReduce(state: &state, action: report(.programStatusChanged(.claudeCode(.done)), from: tabID(1, 1)))

        #expect(state.workspaces[0].tabs[0].attention == .finished)
        #expect(state.layout.workspaces[0].tabs[0].session?.seen == nil)

        // The person selects it, which is seeing it, and that is a change to save.
        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .select), in: 1))

        #expect(state.layout.workspaces[0].tabs[0].session?.seen == "done")
        #expect(effects.contains(.layout(.scheduleSave)))

        workspacesReduce(state: &state, action: report(.programStatusChanged(.claudeCode(.blocked)), from: tabID(1, 1)))

        #expect(state.layout.workspaces[0].tabs[0].session?.seen == nil)
    }

    /// A tab that has not been painted yet keeps what it was saved with, should the
    /// layout be saved before its session answered.
    @Test func tabThatIsStillFindingItsSessionKeepsWhatWasSeen() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[0].tabs[0].session?.seen = "failed"
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))

        #expect(state.layout == layout)
    }

    @Test func outcomeIsSavedByNamesThatDoNotChange() {
        #expect(ProgramActivity.done.savedOutcome == "done")
        #expect(ProgramActivity.failed.savedOutcome == "failed")
        #expect([ProgramActivity.idle, .working, .blocked].compactMap(\.savedOutcome).isEmpty)
        #expect(ProgramActivity(savedOutcome: "done") == .done)
        #expect(ProgramActivity(savedOutcome: "failed") == .failed)
        #expect(ProgramActivity(savedOutcome: "blocked") == nil)
    }

    /// The tab the person has in front of them has seen what finished.
    @Test func tabInFrontThatComesBackFinishedIsNotMarked() {
        var layout = makeLayout()
        var state = WorkspacesState()

        layout.workspaces[0].selectedTab = 1
        workspacesReduce(state: &state, action: .layout(.loaded(layout)))
        workspacesReduce(state: &state, action: report(.attached(title: nil, status: .claudeCode(.done)), from: tabID(1, 1)))

        #expect(state.workspaces[0].tabs[0].attention == nil)
        #expect(state.workspaces[0].tabs[0].status == .claudeCode(.done))
    }

    /// A later view of the same tab is a Reattach: the values of its paint are not
    /// read, because the tab was told them as they changed.
    @Test func laterViewOfATabThatCameBackTakesNothingFromItsPaint() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: report(.attached(title: "first", status: nil), from: tabID(1, 2)))

        expect(report(.attached(title: "second", status: .claudeCode(.done)), from: tabID(1, 2)), on: &state) {
            $0.workspaces[0].tabs[1].relay = TabRelay(session: Self.second, phase: .attached, viewCount: 3)
        }

        #expect(state.workspaces[0].tabs[1].title == "first")
    }

    // MARK: A session that is gone

    /// The shell ended while the app was closed, or the Mac restarted: the tab gets a
    /// fresh shell where its last one was, of its own whatever the setting (0.6), and
    /// Claude Code is brought back in it as in a tab that never had a session, once it
    /// is known whether it can be resumed.
    @Test(arguments: [SessionLoss.unreachable, .sessionEnded])
    func tabWhoseSessionIsGoneAtLaunchGetsANewOneAndItsClaudeSessionBack(loss: SessionLoss) {
        var state = makeRestoredState(config: Self.relayed)

        state.workspaces[0].tabs[0].title = "stale"

        expect(
            report(.sessionLost(loss), from: tabID(1, 1)),
            on: &state,
            effects: [
                .tabs(.endSession(tabID(1, 1))),
                .tabs(.startSession(tabID(1, 1), .direct)),
                .tabs(.checkClaudeSession(tabID(1, 1), ClaudeSession(id: "abc"))),
                .layout(.scheduleSave),
            ]
        ) {
            $0.workspaces[0].tabs[0].relay = nil
            $0.workspaces[0].tabs[0].title = nil
        }

        #expect(state.workspaces[0].tabs[0].directory == "/work")
    }

    @Test func tabWithoutAClaudeSessionWhoseSessionIsGoneGetsAFreshShellAndNothingToResume() {
        var state = makeRestoredState(config: Self.relayed)

        expect(
            report(.sessionLost(.unreachable), from: tabID(1, 2)),
            on: &state,
            effects: [.tabs(.endSession(tabID(1, 2))), .tabs(.startSession(tabID(1, 2), .direct)), .layout(.scheduleSave)]
        ) {
            $0.workspaces[0].tabs[1].relay = nil
        }
    }

    /// The setting as it is now decides what the tab gets in place of the session
    /// that is gone.
    @Test func tabWhoseSessionIsGoneRunsItsOwnShellWhenTheSettingIsOffNow() {
        var state = makeRestoredState()

        expect(
            report(.sessionLost(.unreachable), from: tabID(1, 2)),
            on: &state,
            effects: [.tabs(.endSession(tabID(1, 2))), .tabs(.startSession(tabID(1, 2), .direct)), .layout(.scheduleSave)]
        ) {
            $0.workspaces[0].tabs[1].relay = nil
        }
    }

    /// The tab has no session to keep any more, which is a change to the layout.
    @Test func sessionThatIsGoneIsTakenOutOfTheLayout() {
        var state = makeRestoredState()

        expect(
            report(.sessionLost(.unreachable), from: tabID(1, 2)),
            on: &state,
            effects: [.tabs(.endSession(tabID(1, 2))), .tabs(.startSession(tabID(1, 2), .direct)), .layout(.scheduleSave)]
        ) {
            $0.workspaces[0].tabs[1].relay = nil
        }

        #expect(state.layout.workspaces[0].tabs[1].session == nil)
    }

    /// A session that is there and cannot be spoken to is not replaced: a second
    /// program on the same work would be worse. The tab says so, in a view it asks
    /// for, and keeps its session, which closing the tab ends.
    @Test(arguments: [SessionLoss.protocolError, .otherVersion, .replaced, .couldNotStart(.missingExecutable)])
    func tabWhoseSessionCannotBeSpokenToAtLaunchSaysSoAndStartsNothing(loss: SessionLoss) {
        var state = makeRestoredState()

        expect(report(.sessionLost(loss), from: tabID(1, 1)), on: &state, effects: [.tabs(.attachTerminal(tabID(1, 1)))]) {
            $0.workspaces[0].tabs[0].relay = TabRelay(session: Self.first, phase: .lost(loss))
        }
    }

    /// A session that ends while the app runs is not replaced: the tab says so.
    @Test func sessionThatEndsWhileTheAppRunsIsNotReplaced() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: report(.attached(title: nil, status: nil), from: tabID(1, 2)))

        expect(report(.sessionLost(.sessionEnded), from: tabID(1, 2)), on: &state) {
            $0.workspaces[0].tabs[1].relay = TabRelay(session: Self.second, phase: .lost(.sessionEnded), viewCount: 2)
        }
    }

    // MARK: Quitting

    /// Quitting leaves a tab's session running, so the question before it is about
    /// the tabs whose shells end with the app, and no others.
    @Test func quittingAsksOnlyAboutTheTabsWhoseShellsEndWithTheApp() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .closing(.quitRequested(isSystemShutdown: false)))

        #expect(effects == [.closing(.checkRunningProcesses(.app, tabs: [tabID(1, 3)]))])
        #expect(state.tabsThatEndWithTheApp == [tabID(1, 3)])
    }

    /// Closing a tab ends its session, so that still asks.
    @Test func closingATabThatRunsInASessionStillAsksWhatRunsInIt() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .closeRequested), in: 1))

        #expect(effects == [.closing(.checkRunningProcesses(.tab(tabID(1, 1)), tabs: [tabID(1, 1)]))])
    }

    /// With the layout kept, the sessions are found again at the next launch, and
    /// quitting ends none.
    @Test func quittingWithTheLayoutKeptEndsNoSession() {
        var state = makeRestoredState()

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(effects == [.layout(.cancelSave), .layout(.checkDirectories([tabID(1, 1), tabID(1, 2), tabID(1, 3)])), .remotes(.disconnectAll)])
    }

    /// With no layout kept, nobody would find the sessions again: quitting ends
    /// each, and leaves the tabs that run their own shells to end with the app.
    @Test(arguments: [LayoutPhase.off, .suspended(message: "newer"), .idle])
    func quittingWithoutALayoutEndsEverySession(phase: LayoutPhase) {
        var state = makeRestoredState()

        state.layoutPhase = phase

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(effects == [.tabs(.endSessionNow(tabID(1, 1), Self.first)), .tabs(.endSessionNow(tabID(1, 2), Self.second)), .remotes(.disconnectAll)])
        #expect(state.layoutPhase == .closed)
    }

    /// A save that failed is tried again, and the layout is still what the next
    /// launch reads: the sessions are left for it.
    @Test func quittingAfterASaveThatFailedEndsNoSession() {
        var state = makeRestoredState()

        state.layoutPhase = .failed(message: "the disk is full")

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(effects == [.layout(.cancelSave), .layout(.checkDirectories([tabID(1, 1), tabID(1, 2), tabID(1, 3)])), .remotes(.disconnectAll)])
    }

    /// The app is told twice that it quits, or once more while its last save is
    /// under way: the saving is over by then, which is not "no layout is kept". The
    /// sessions the first time left for the next launch are not ended by the second.
    @Test(arguments: [LayoutPhase.closing, .closed])
    func secondNoticeThatTheAppQuitsEndsNoSession(phase: LayoutPhase) {
        var state = makeRestoredState()

        state.layoutPhase = phase

        expect(.appWillQuit, on: &state) {
            $0.layoutPhase = .closed
        }
    }

    @Test func quittingTwiceWithTheLayoutKeptEndsNoSession() {
        var state = makeRestoredState()

        workspacesReduce(state: &state, action: .appWillQuit)

        #expect(workspacesReduce(state: &state, action: .appWillQuit).isEmpty)
    }

    /// Which sessions end with an app that keeps no layout, by where each tab is
    /// with its session: one the tab has or is finding again, and one that is there
    /// and cannot be spoken to. A session another Hangar shows is that one's, and
    /// one that is gone, or never started, is nobody's to end.
    @Test(arguments: [
        (TabRelayPhase.rejoining, true),
        (.attached, true),
        (.detached, true),
        (.lost(.otherVersion), true),
        (.lost(.protocolError), true),
        (.lost(.replaced), false),
        (.lost(.sessionEnded), false),
        (.lost(.unreachable), false),
        (.lost(.couldNotStart(.timedOut)), false),
    ])
    func quittingWithoutALayoutEndsTheSessionsNobodyWouldFindAgain(phase: TabRelayPhase, ends: Bool) {
        var state = makeRestoredState()

        state.layoutPhase = .off
        state.workspaces[0].tabs[0].relay?.phase = phase
        state.workspaces[0].tabs[1].relay = nil

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(effects == (ends ? [.tabs(.endSessionNow(tabID(1, 1), Self.first))] : []) + [.remotes(.disconnectAll)])
    }

    /// A tab on the relay that was told of no session has none to end.
    @Test func quittingWithoutALayoutEndsNothingForATabWithoutASession() {
        var state = makeRestoredState()

        state.layoutPhase = .off
        state.workspaces[0].tabs[0].relay = TabRelay()
        state.workspaces[0].tabs[1].relay = nil

        #expect(workspacesReduce(state: &state, action: .appWillQuit) == [.remotes(.disconnectAll)])
    }

    // MARK: Closing

    /// Closing a tab ends its shell through the tab's terminal, which tells its
    /// session. A session that is there and cannot be spoken to hears nothing of
    /// that, so it is ended by its process as well. No other session is: one the
    /// tab speaks to is told, one another Hangar shows is left to it, and one that
    /// is gone is gone.
    @Test(arguments: [
        (TabRelayPhase.lost(.otherVersion), true),
        (.lost(.protocolError), true),
        (.lost(.replaced), false),
        (.lost(.sessionEnded), false),
        (.lost(.unreachable), false),
        (.lost(.couldNotStart(.timedOut)), false),
        (.attached, false),
        (.detached, false),
        (.rejoining, false),
    ])
    func closingATabEndsByItsProcessOnlyASessionItCannotSpeakTo(phase: TabRelayPhase, endsByProcess: Bool) {
        var state = makeRestoredState()

        state.workspaces[0].tabs[0].relay?.phase = phase

        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .tab(tabID(1, 1)), processNames: [])))
        let ended: [WorkspacesEffect] = endsByProcess
            ? [.tabs(.endSession(tabID(1, 1))), .tabs(.endSessionNow(tabID(1, 1), Self.first))]
            : [.tabs(.endSession(tabID(1, 1)))]

        #expect(effects.filter { $0 != .layout(.scheduleSave) } == ended)
        #expect(state.workspaces[0].tabs.map(\.id) == [tabID(1, 2), tabID(1, 3)])
    }

    /// The same for every tab of a workspace that closes.
    @Test func closingAWorkspaceEndsByItsProcessTheSessionOfATabThatCannotSpeakToIt() {
        var state = makeRestoredState()

        state.workspaces.append(.sample(id: 2, tabs: [1], selected: 1))
        state.workspaces[0].tabs[1].relay?.phase = .lost(.otherVersion)

        let effects = workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: .workspace(1), processNames: [])))

        #expect(effects.filter { $0 != .layout(.scheduleSave) } == [
            .tabs(.endSession(tabID(1, 1))),
            .tabs(.endSession(tabID(1, 2))),
            .tabs(.endSessionNow(tabID(1, 2), Self.second)),
            .tabs(.endSession(tabID(1, 3))),
        ])
    }
}
