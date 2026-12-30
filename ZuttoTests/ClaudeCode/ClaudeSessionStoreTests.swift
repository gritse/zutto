//
//  ClaudeSessionStoreTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// How the store finds the Claude Code session of a tab and brings it back. It runs
/// against fakes, so no shell is started and Claude Code is never run.
///
/// The store asks a moment after Claude Code's report. These tests wait until the
/// store says that no question is on its way any more, however long that takes on a
/// busy Mac, and then assert what happened. None waits for an amount of time.
@MainActor
struct ClaudeSessionStoreTests {
    private static let delay = Duration.milliseconds(20)

    private static let session = "b7300cd9-e472-49ee-bd42-1f06a7111317"
    private static let claude = RunningProgram(pid: 42, executable: "/Users/me/.local/share/claude/versions/2.1.330")

    private let sessions = FakeTerminalSessions()
    private let listing = FakeClaudeSessionListing()
    private let layouts = InMemoryLayoutStore()
    private let store: WorkspacesStore

    init() {
        store = WorkspacesStore(
            sessions: sessions,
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
            claudeSessions: listing,
            remoteMachinesLoader: FakeRemoteMachinesLoader(),
            remoteConnections: FakeRemoteConnections(),
            daemon: FakeDaemonWatcher(),
            daemonCleanup: FakeDaemonCleanup(),
            agent: FakeAgentChannel(),
            remoteAgents: { _ in FakeAgentChannel() },
            updates: FakeAppUpdates(),
            claudeSessionDelay: Self.delay
        )
    }

    /// Claude Code runs in the first tab and reports that it is idle.
    private func startClaudeCode() {
        store.appear()

        sessions.foregroundPrograms[tabID(1, 1)] = Self.claude
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode()))
    }

    private var sessionOfFirstTab: String? {
        store.state.workspaces[0].tabs[0].claudeSession?.id
    }

    /// A store that starts from what this one saved, with terminals of its own. It is
    /// waited for until it has found out whether its sessions can be resumed.
    private func relaunch(_ sessions: FakeTerminalSessions) async throws -> WorkspacesStore {
        let relaunched = WorkspacesStore(
            sessions: sessions,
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
            claudeSessions: listing,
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

        await settled(relaunched)

        return relaunched
    }

    /// Waits until every question a store asked Claude Code has been answered or
    /// dropped: this test's own store, unless another is named.
    private func settled(_ store: WorkspacesStore? = nil) async {
        let store = store ?? self.store

        await waitUntil(timeout: .seconds(30)) { store.hasNoClaudeQuestionOnItsWay }

        #expect(store.hasNoClaudeQuestionOnItsWay)
    }

    // MARK: Finding

    @Test func tabThatRunsClaudeCodeGetsItsSession() async throws {
        listing.sessions[42] = Self.session

        startClaudeCode()

        await settled()

        #expect(sessionOfFirstTab == Self.session)
        #expect(listing.asked == [Self.claude])
    }

    @Test func sessionIsNotAskedForRightAway() {
        listing.sessions[42] = Self.session

        startClaudeCode()

        #expect(listing.asked.isEmpty)
        #expect(sessionOfFirstTab == nil)
    }

    @Test func reportsThatFollowEachOtherEndInOneQuestion() async throws {
        listing.sessions[42] = Self.session

        startClaudeCode()
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.working)))
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.done)))

        await settled()

        #expect(listing.asked == [Self.claude])
    }

    @Test func sessionThatIsNotListedIsAskedForAFewTimesAndThenLeft() async throws {
        startClaudeCode()

        await settled()

        #expect(listing.asked == [Self.claude, Self.claude, Self.claude])
        #expect(sessionOfFirstTab == nil)
    }

    /// Claude Code goes on listing the old session for a moment after `/clear`, so an
    /// answer that changes nothing is asked for once more, and no more than that.
    @Test func sessionThatIsListedAsBeforeIsAskedForOnceMore() async throws {
        listing.sessions[42] = Self.session

        startClaudeCode()

        await settled()

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.idle)))

        await settled()

        #expect(listing.asked == [Self.claude, Self.claude, Self.claude])
        #expect(sessionOfFirstTab == Self.session)
    }

    @Test func sessionThatChangedIsTakenFromTheLaterAnswer() async throws {
        let newSession = "f0fea11f-eece-4685-973c-0e069bb8134f"

        listing.sessions[42] = Self.session

        startClaudeCode()

        await settled()

        listing.sessions[42] = newSession
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.idle)))

        await settled()

        #expect(sessionOfFirstTab == newSession)
        #expect(layouts.layout?.workspaces[0].tabs[0].claude?.id == newSession)
    }

    /// Claude Code says that it is at work again with every new message. The session
    /// cannot have changed, so Claude Code is not run for those.
    @Test func reportsThatRepeatThatClaudeCodeIsAtWorkAskNothing() async throws {
        listing.sessions[42] = Self.session

        startClaudeCode()
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.working)))

        await settled()

        let askedBefore = listing.asked.count

        for _ in 1...5 {
            sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode(.working)))
        }

        await settled()

        #expect(listing.asked.count == askedBefore)
    }

    /// Over `ssh` the status comes from another machine. What runs here must not be
    /// run as if it were Claude Code.
    @Test func programThatIsNotClaudeCodeIsNeverRun() async throws {
        store.appear()

        sessions.foregroundPrograms[tabID(1, 1)] = RunningProgram(pid: 42, executable: "/usr/bin/ssh")
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode()))

        await settled()

        #expect(listing.asked.isEmpty)
        #expect(sessionOfFirstTab == nil)
    }

    @Test func shellBackAtItsPromptIsNotAskedAbout() async throws {
        store.appear()

        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode()))

        await settled()

        #expect(listing.asked.isEmpty)
    }

    @Test func questionThatFailsIsAskedOnceAndLeavesTheTabAsItWas() async throws {
        listing.error = .unreadable

        startClaudeCode()

        await settled()

        #expect(listing.asked == [Self.claude])
        #expect(sessionOfFirstTab == nil)
    }

    @Test func tabThatClosedIsNotAskedAbout() async throws {
        listing.sessions[42] = Self.session

        store.appear()
        store.perform(.newTab)

        sessions.foregroundPrograms[tabID(1, 2)] = Self.claude
        sessions.onEvent(tabID(1, 2), .programStatusChanged(.claudeCode()))

        store.send(.tabs(.tab(tabID(1, 2), .closeRequested), in: 1))

        await settled()

        #expect(listing.asked.isEmpty)
    }

    @Test func sessionAskedForJustBeforeAMoveIsFoundUnderTheNewID() async throws {
        listing.sessions[42] = Self.session

        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)

        sessions.foregroundPrograms[tabID(1, 2)] = Self.claude
        sessions.onEvent(tabID(1, 2), .programStatusChanged(.claudeCode()))

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        await settled()

        #expect(store.state.workspaces[1].tabs[1].claudeSession?.id == Self.session)
        #expect(listing.asked == [Self.claude])
    }

    @Test func questionForTheOldIDOfAMovedTabIsDropped() async throws {
        listing.sessions[42] = Self.session

        store.appear()
        store.perform(.newTab)
        store.send(.addWorkspace)

        sessions.foregroundPrograms[tabID(1, 2)] = Self.claude
        sessions.onEvent(tabID(1, 2), .programStatusChanged(.claudeCode()))

        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        // Were the question for the old id still waiting, it would find Claude Code there.
        sessions.foregroundPrograms[tabID(1, 2)] = Self.claude

        await settled()

        #expect(listing.asked == [Self.claude])
    }

    /// A tab that came back with a session, and is moved before the check whether the
    /// session can be resumed has answered.
    @Test func sessionCheckedAfterAMoveIsResumedInTheMovedTab() async throws {
        layouts.layout = SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 1,
                    tabs: [SavedTab(number: 1), SavedTab(number: 2, claude: SavedClaudeSession(id: Self.session))],
                    selectedTab: 1,
                    createdTabCount: 2
                ),
                SavedWorkspace(id: 2, tabs: [SavedTab(number: 1)], selectedTab: 1, createdTabCount: 1),
            ],
            selection: 1,
            createdCount: 2
        )

        store.appear()
        store.send(.workspace(2, .tabsDropped([tabID(1, 2)])))

        await settled()

        #expect(sessions.enteredCommands == [tabID(2, 2): "claude --resume \(Self.session)"])
    }

    // MARK: Saving and bringing back

    @Test func sessionThatWasFoundIsSaved() async throws {
        listing.sessions[42] = Self.session

        startClaudeCode()

        await settled()

        #expect(layouts.layout?.workspaces[0].tabs[0].claude?.id == Self.session)
    }

    @Test func sessionComesBackInANewStoreAndIsResumedInItsTab() async throws {
        listing.sessions[42] = Self.session

        startClaudeCode()

        await settled()

        store.send(.appWillQuit)

        let relaunchedSessions = FakeTerminalSessions()
        let relaunched = try await relaunch(relaunchedSessions)

        #expect(relaunchedSessions.calls == [
            .apply(.inAppView),
            .start(tabID(1, 1), shell: .direct, directory: nil),
            .enter(tabID(1, 1), command: "claude --resume \(Self.session)"),
        ])
        #expect(relaunched.state.workspaces[0].tabs[0].claudeSession == ClaudeSession(id: Self.session))
    }

    /// A session that never got a prompt cannot be resumed.
    @Test func sessionWithoutAConversationComesBackAsANewClaudeCode() async throws {
        listing.sessions[42] = Self.session
        listing.emptySessions = [Self.session]

        startClaudeCode()

        await settled()

        store.send(.appWillQuit)

        let relaunchedSessions = FakeTerminalSessions()

        _ = try await relaunch(relaunchedSessions)

        #expect(relaunchedSessions.enteredCommands == [tabID(1, 1): "claude"])
    }

    @Test func claudeCodeWithItsOwnFolderIsFoundSavedAndResumedWithIt() async throws {
        let claude = RunningProgram(
            pid: 42,
            executable: Self.claude.executable,
            environment: ["CLAUDE_CONFIG_DIR": "/Users/me/.claude-work", "HOME": "/Users/me"]
        )

        listing.sessions[42] = Self.session

        store.appear()

        sessions.foregroundPrograms[tabID(1, 1)] = claude
        sessions.onEvent(tabID(1, 1), .programStatusChanged(.claudeCode()))

        await settled()

        #expect(layouts.layout?.workspaces[0].tabs[0].claude?.configFolder == "/Users/me/.claude-work")

        store.send(.appWillQuit)

        let relaunchedSessions = FakeTerminalSessions()

        _ = try await relaunch(relaunchedSessions)

        #expect(relaunchedSessions.enteredCommands == [
            tabID(1, 1): "CLAUDE_CONFIG_DIR='/Users/me/.claude-work' claude --resume \(Self.session)",
        ])
    }

    @Test func tabWithoutASessionComesBackAsAPlainShell() async throws {
        store.appear()
        store.send(.appWillQuit)

        let relaunchedSessions = FakeTerminalSessions()

        _ = try await relaunch(relaunchedSessions)

        #expect(relaunchedSessions.enteredCommands.isEmpty)
    }

    // MARK: Importing sessions that run elsewhere

    private static let elsewhere = RunningClaudeSession.sample(7, folder: "/Users/me/src", name: "fix the build")

    @Test func firstLaunchWithASessionElsewhereOffersTheImport() async throws {
        listing.running = [Self.elsewhere]

        store.appear()

        await settled()

        #expect(store.state.claudeImport == ClaudeImport(phase: .loaded, sessions: [Self.elsewhere]))
        #expect(store.claudeImportSheet?.claudeImport == store.state.claudeImport)
    }

    @Test func firstLaunchWithoutSessionsOffersNothing() async throws {
        store.appear()

        await settled()

        #expect(store.state.claudeImport == nil)
    }

    @Test func launchWithASavedLayoutOffersNothing() async throws {
        layouts.layout = SavedLayout(workspaces: [SavedWorkspace(id: 1, tabs: [SavedTab(number: 1)])], createdCount: 1)
        listing.running = [Self.elsewhere]

        store.appear()

        await settled()

        #expect(store.state.claudeImport == nil)
    }

    @Test func menuCommandListsTheSessionsThatAreNotInZutto() async throws {
        store.appear()

        // Claude Code runs in Zutto's own tab as process 42, and elsewhere as process 7.
        sessions.foregroundPrograms[tabID(1, 1)] = Self.claude
        listing.running = [.sample(42), Self.elsewhere]

        store.perform(.importClaudeSessions)

        #expect(store.state.claudeImport == ClaudeImport())

        await settled()

        #expect(store.state.claudeImport == ClaudeImport(phase: .loaded, sessions: [Self.elsewhere]))
    }

    @Test func menuCommandSaysWhenClaudeCodeCannotBeAsked() async throws {
        store.appear()
        listing.error = .notInstalled

        store.perform(.importClaudeSessions)

        await settled()

        #expect(store.state.claudeImport?.phase == .failed(message: "Claude Code was not found on this Mac."))
    }

    @Test func importStartsAShellInTheSessionsFolderAndEntersTheResumeCommand() async throws {
        store.appear()
        listing.running = [Self.elsewhere]
        store.perform(.importClaudeSessions)

        await settled()

        store.send(.claudeImport(.setTicked(Self.elsewhere.id, true)))
        store.send(.claudeImport(.confirmed))

        #expect(sessions.calls.suffix(2) == [
            .start(tabID(2, 1), shell: .direct, directory: "/Users/me/src"),
            .enter(tabID(2, 1), command: "claude --resume \(Self.elsewhere.id)"),
        ])
        #expect(store.state.selection == 2)
        #expect(store.claudeImportSheet == nil)
    }

    @Test func sessionThatNeverGotAPromptIsListedAsOneWithoutAConversation() async throws {
        store.appear()
        listing.running = [Self.elsewhere, .sample(8)]
        listing.emptySessions = [RunningClaudeSession.sampleID(8)]

        store.perform(.importClaudeSessions)

        await settled()

        #expect(store.state.claudeImport?.sessions.map(\.hasConversation) == [true, false])
    }

    @Test func sheetThatWasClosedAndOpenedAgainShowsTheAnswerToItsOwnQuestion() async throws {
        store.appear()

        // The question of the first launch is answered before the person asks.
        await settled()

        listing.holdsAnswers = true
        listing.running = [Self.elsewhere]
        store.perform(.importClaudeSessions)

        await waitUntil { listing.heldQuestions == 1 }

        // The sheet is closed while Claude Code is still being asked, and opened again
        // when another session runs.
        store.send(.claudeImport(.cancelled))
        listing.running = [.sample(8)]
        store.perform(.importClaudeSessions)

        await waitUntil { listing.heldQuestions == 2 }

        listing.answerHeldQuestions()

        await waitUntil { store.state.claudeImport?.phase == .loaded }

        #expect(store.state.claudeImport?.sessions == [.sample(8)])
    }

    @Test func dismissingTheSheetImportsNothing() async throws {
        store.appear()
        listing.running = [Self.elsewhere]
        store.perform(.importClaudeSessions)

        await settled()

        store.send(.claudeImport(.setTicked(Self.elsewhere.id, true)))

        // What the sheet does when it is dismissed.
        store.claudeImportSheet = nil

        #expect(store.state.workspaces.map(\.id) == [1])
        #expect(store.state.claudeImport == nil)
    }
}
