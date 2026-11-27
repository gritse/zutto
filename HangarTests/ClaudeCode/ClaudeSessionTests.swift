//
//  ClaudeSessionTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// Which Claude Code session a tab is kept with, when the tab forgets it, and how it
/// comes back after a relaunch.
struct ClaudeSessionTests {
    private static let session = ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317")
    private static let newSession = ClaudeSession(id: "f0fea11f-eece-4685-973c-0e069bb8134f")

    /// A session of a Claude Code that keeps its files in a folder of its own.
    private static let sessionElsewhere = ClaudeSession(id: session.id, configFolder: "/Users/me/.claude-work")

    /// Two tabs with Claude Code running in the second, which has the given session.
    private func workspace(session: ClaudeSession? = nil) -> Workspace {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1, claudeCode: [2])

        workspace.tabs[1].claudeSession = session

        return workspace
    }

    /// A window whose layout was brought back: one workspace with two tabs, the first
    /// saved with the given session.
    private func restored(session: ClaudeSession?) -> (state: WorkspacesState, effects: [WorkspacesEffect]) {
        let tab = SavedTab(number: 1, claude: session?.saved)

        let layout = SavedLayout(
            workspaces: [
                SavedWorkspace(
                    id: 1,
                    tabs: [tab, SavedTab(number: 2)],
                    selectedTab: 1,
                    createdTabCount: 2
                ),
            ],
            selection: 1,
            createdCount: 1
        )

        var state = WorkspacesState()
        let effects = workspacesReduce(state: &state, action: .layoutLoaded(layout))

        return (state, effects)
    }

    // MARK: Finding

    @Test(arguments: [ProgramActivity.idle, .working, .blocked, .done, .failed])
    func everyReportAsksWhichSessionItIsWhileTheTabHasNone(activity: ProgramActivity) {
        var workspace = workspace()

        workspace.tabs[1].status = .claudeCode(activity)

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(activity))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        )
    }

    @Test(arguments: [ProgramActivity.working, .blocked, .done, .failed])
    func reportOfANewActivityAsksWhetherTheSessionIsStillTheSame(activity: ProgramActivity) {
        var workspace = workspace(session: Self.session)

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(activity))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: Self.session)]
        ) {
            $0.tabs[1].status = .claudeCode(activity)
            $0.tabs[1].attention = Attention(activity)
        }
    }

    /// After `/clear` Claude Code is idle as before, in another session.
    @Test func reportThatClaudeCodeIsIdleAsksEvenWhenItWasIdleBefore() {
        var workspace = workspace(session: Self.session)

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(.idle))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: Self.session)]
        )
    }

    /// Claude Code repeats that it is at work with every new message, many times in a
    /// long task. The session cannot have changed, and asking would run Claude Code
    /// each time.
    @Test(arguments: [ProgramActivity.working, .blocked, .done, .failed])
    func reportThatRepeatsAnActivityThatIsNotIdleAsksNothing(activity: ProgramActivity) {
        var workspace = workspace(session: Self.session)

        workspace.tabs[1].status = .claudeCode(activity)

        expect(.terminal(tabID(2), .programStatusChanged(.claudeCode(activity))), on: &workspace)
    }

    @Test(arguments: [ProgramActivity.idle, .working, .blocked, .done, .failed])
    func firstReportFromClaudeCodeAsksWhichSessionItIsIn(activity: ProgramActivity) {
        var workspace = workspace()

        expect(
            .terminal(tabID(2), .programStatusChanged(.claudeCode(activity))),
            on: &workspace,
            effects: [.findClaudeSession(tabID(2), known: nil)]
        ) {
            $0.tabs[1].status = .claudeCode(activity)
            $0.tabs[1].attention = Attention(activity)
        }
    }

    @Test func reportFromAnotherProgramAsksForNoSession() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)
        let status = ProgramStatus(program: "codex", activity: .idle)

        expect(.terminal(tabID(2), .programStatusChanged(status)), on: &workspace) {
            $0.tabs[1].status = status
        }
    }

    @Test func sessionThatWasFoundIsKeptWithItsTab() {
        var workspace = workspace()

        expect(.claudeSessionFound(tabID(2), Self.session), on: &workspace) {
            $0.tabs[1].claudeSession = Self.session
        }
    }

    @Test func sessionThatChangedTakesThePlaceOfTheOneBefore() {
        var workspace = workspace(session: Self.session)

        expect(.claudeSessionFound(tabID(2), Self.newSession), on: &workspace) {
            $0.tabs[1].claudeSession = Self.newSession
        }
    }

    @Test func sessionFoundAfterClaudeCodeIsGoneIsNotKept() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        expect(.claudeSessionFound(tabID(2), Self.session), on: &workspace)
    }

    @Test func sessionOfUnknownTabChangesNothing() {
        var workspace = workspace()

        expect(.claudeSessionFound(tabID(99), Self.session), on: &workspace)
    }

    // MARK: Forgetting

    @Test func sessionIsForgottenWhenClaudeCodeIsGone() {
        var workspace = workspace(session: Self.session)

        expect(.terminal(tabID(2), .programStatusChanged(nil)), on: &workspace) {
            $0.tabs[1].status = nil
            $0.tabs[1].claudeSession = nil
        }
    }

    @Test func sessionIsForgottenWhenAnotherProgramReports() {
        var workspace = workspace(session: Self.session)
        let status = ProgramStatus(program: "codex", activity: .idle)

        expect(.terminal(tabID(2), .programStatusChanged(status)), on: &workspace) {
            $0.tabs[1].status = status
            $0.tabs[1].claudeSession = nil
        }
    }

    /// A tab that came back with a session, which was resumed or could not be, and is
    /// then used as a plain shell.
    @Test func sessionIsForgottenWhenACommandIsEnteredAtTheShell() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].claudeSession = Self.session

        expect(.terminal(tabID(2), .commandEntered(directory: "/tmp")), on: &workspace) {
            $0.tabs[1].directory = "/tmp"
            $0.tabs[1].claudeSession = nil
        }
    }

    /// Before, a shell that could not tell where it was reported nothing, and the tab
    /// kept its session.
    @Test func sessionIsForgottenEvenWhenTheShellCannotTellWhereItIs() {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[1].directory = "/tmp"
        workspace.tabs[1].claudeSession = Self.session

        expect(.terminal(tabID(2), .commandEntered(directory: nil)), on: &workspace) {
            $0.tabs[1].claudeSession = nil
        }
    }

    @Test func sessionIsKeptWhenReturnIsPressedInsideClaudeCode() {
        var workspace = workspace(session: Self.session)

        expect(.terminal(tabID(2), .commandEntered(directory: "/tmp")), on: &workspace) {
            $0.tabs[1].directory = "/tmp"
        }
    }

    // MARK: Saving

    @Test(arguments: [true, false])
    func sessionIsSavedWithItsTabWhetherOrNotDirectoriesAre(withDirectories: Bool) {
        let saved = workspace(session: Self.session).saved(withDirectories: withDirectories)

        #expect(saved.tabs.map(\.claude) == [nil, SavedClaudeSession(id: Self.session.id)])
    }

    @Test func configFolderIsSavedWithTheSession() {
        let saved = workspace(session: Self.sessionElsewhere).saved(withDirectories: true)

        #expect(saved.tabs[1].claude == SavedClaudeSession(id: Self.session.id, configFolder: "/Users/me/.claude-work"))
    }

    @Test func sessionThatWasFoundStartsASave() {
        var state = restored(session: nil).state

        state.workspaces[0].tabs[0].status = .claudeCode()

        expect(
            .tabs(.claudeSessionFound(tabID(1, 1), Self.session), in: 1),
            on: &state,
            effects: [.checkDirectories([tabID(1, 1), tabID(1, 2)])]
        ) {
            $0.workspaces[0].tabs[0].claudeSession = Self.session
        }
    }

    @Test func sessionThatIsFoundAgainStartsNoSave() {
        var state = restored(session: Self.session).state

        state.workspaces[0].tabs[0].status = .claudeCode()

        expect(.tabs(.claudeSessionFound(tabID(1, 1), Self.session), in: 1), on: &state)
    }

    // MARK: Bringing back

    @Test(arguments: [
        ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317"),
        ClaudeSession(id: "b7300cd9-e472-49ee-bd42-1f06a7111317", configFolder: "/Users/me/.claude-work"),
    ])
    func savedSessionComesBackWithItsTab(session: ClaudeSession) {
        let state = restored(session: session).state

        #expect(state.workspaces[0].tabs.map(\.claudeSession) == [session, nil])
    }

    @Test func tabThatComesBackWithASessionAsksWhetherItCanBeResumed() {
        let effects = restored(session: Self.session).effects

        #expect(effects == [
            .tabs(.startSession(tabID(1, 1))),
            .tabs(.checkClaudeSession(tabID(1, 1), Self.session)),
            .tabs(.startSession(tabID(1, 2))),
        ])
    }

    @Test func tabThatComesBackWithoutASessionGetsAPlainShell() {
        let effects = restored(session: nil).effects

        #expect(effects == [.tabs(.startSession(tabID(1, 1))), .tabs(.startSession(tabID(1, 2)))])
    }

    @Test func sessionThatCanBeResumedIsResumedInItsShell() {
        var state = restored(session: Self.session).state

        expect(
            .tabs(.claudeSessionChecked(tabID(1, 1), canResume: true), in: 1),
            on: &state,
            effects: [.tabs(.enterCommand(tabID(1, 1), "claude --resume \(Self.session.id)"))]
        )
    }

    /// A session that never got a prompt: Claude Code keeps no conversation for it.
    @Test func sessionThatCannotBeResumedGetsClaudeCodeStartedAnew() {
        var state = restored(session: Self.session).state

        expect(
            .tabs(.claudeSessionChecked(tabID(1, 1), canResume: false), in: 1),
            on: &state,
            effects: [.tabs(.enterCommand(tabID(1, 1), "claude"))]
        )
    }

    @Test func sessionOfAClaudeCodeWithItsOwnFolderIsResumedWithThatFolder() {
        var state = restored(session: Self.sessionElsewhere).state

        expect(
            .tabs(.claudeSessionChecked(tabID(1, 1), canResume: true), in: 1),
            on: &state,
            effects: [
                .tabs(.enterCommand(
                    tabID(1, 1),
                    "CLAUDE_CONFIG_DIR='/Users/me/.claude-work' claude --resume \(Self.session.id)"
                )),
            ]
        )
    }

    /// The layout is a file anyone can edit, and the id ends up in a shell.
    @Test(arguments: [true, false])
    func savedSessionThatIsNotAnIdEntersNothingInTheShell(canResume: Bool) {
        var state = restored(session: ClaudeSession(id: "x; rm -rf ~")).state

        expect(.tabs(.claudeSessionChecked(tabID(1, 1), canResume: canResume), in: 1), on: &state)
    }

    @Test func answerForATabWithoutASessionEntersNothing() {
        var state = restored(session: Self.session).state

        expect(.tabs(.claudeSessionChecked(tabID(1, 2), canResume: true), in: 1), on: &state)
    }

    @Test func answerForAnUnknownTabEntersNothing() {
        var state = restored(session: Self.session).state

        expect(.tabs(.claudeSessionChecked(tabID(1, 99), canResume: true), in: 1), on: &state)
    }
}
