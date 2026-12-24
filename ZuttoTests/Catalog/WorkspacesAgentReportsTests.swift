//
//  WorkspacesAgentReportsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a catalog's tabs take from what its agent tells beside the catalog: the dot
/// and the sound from `status` events alone, one sound for each change and none for
/// a snapshot, the stream's own report not taken; the title of a tab that is not
/// attached; the directory a new tab starts in and the program the question before
/// closing names, from `facts`.
struct WorkspacesAgentReportsTests {
    private static let session = CatalogSamples.sessionID

    private static func status(_ state: String, app: String = "pi") -> CatalogEvent {
        .status([session: [CatalogProgramStatus(id: "", state: state, app: app)]])
    }

    private static func sounds(_ effects: [WorkspacesEffect]) -> Int {
        effects.count { if case .playSound = $0 { true } else { false } }
    }

    /// A program that gets blocked is heard once; the same report again is no news,
    /// nor is going on with the work; finishing is heard again.
    @Test func eachChangeOfTheAgentsStatusIsHeardOnce() {
        var state = CatalogWindowSamples.mirrored()

        // Nobody looks at the tab: what it asks for stays.
        state.isWindowActive = false

        let blocked = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("blocked"))))

        #expect(Self.sounds(blocked) == 1)
        #expect(state.workspaces[0].tabs[0].status == ProgramStatus(program: "pi", activity: .blocked))

        let again = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("blocked"))))
        let working = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("working"))))
        let done = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("done"))))

        #expect(Self.sounds(again) == 0)
        #expect(Self.sounds(working) == 0)
        #expect(Self.sounds(done) == 1)
        #expect(state.workspaces[0].tabs[0].attention == .finished)

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .status([Self.session: []]))))

        #expect(state.workspaces[0].tabs[0].status == nil)
    }

    /// When a state of a program began (`entered`) says nothing to the window: a
    /// report that differs from the one before in its times alone makes no sound and
    /// marks no tab, whether the tab still asks for attention or the person has seen
    /// what it came to. The window keeps the record as it was told, and draws nothing
    /// from the times.
    @Test(arguments: ["blocked", "done"])
    func statusThatDiffersInItsTimesAloneMakesNoSoundAndNoMark(state reported: String) {
        var state = CatalogWindowSamples.mirrored()

        state.isWindowActive = false

        let told: ([String: Int]?) -> WorkspacesAction = { entered in
            .catalog(.told(.thisMac, .status([Self.session: [CatalogProgramStatus(id: "", state: reported, app: "pi", entered: entered)]])))
        }

        #expect(Self.sounds(workspacesReduce(state: &state, action: told(nil))) == 1)

        let asking = state.workspaces
        let timed = workspacesReduce(state: &state, action: told([reported: 1_798_113_600_000]))

        #expect(Self.sounds(timed) == 0)
        #expect(state.workspaces == asking)
        #expect(state.workspaces[0].tabs[0].attention != nil)

        // The person has seen it since.
        state.workspaces[0].tabs[0].outcomeWasSeen = true

        let seen = state.workspaces
        let timedAgain = workspacesReduce(state: &state, action: told(["working": 1_798_113_000_000, reported: 1_798_113_900_000]))
        let untimed = workspacesReduce(state: &state, action: told(nil))

        #expect(Self.sounds(timedAgain) == 0)
        #expect(Self.sounds(untimed) == 0)
        #expect(state.workspaces == seen)
        #expect(state.workspaces[0].tabs[0].outcomeWasSeen)
        #expect(state.catalog.machines[.thisMac]?.statuses[Self.session] == [CatalogProgramStatus(id: "", state: reported, app: "pi")])
    }

    /// What a snapshot tells happened while the window did not hear: the tab is
    /// marked, without a sound.
    @Test func snapshotMarksTheTabWithoutASound() {
        var state = CatalogWindowSamples.connected()

        state.isWindowActive = false
        let snapshot = CatalogEvent.snapshot(
            CatalogSamples.catalog(revision: 3),
            statuses: [Self.session: [CatalogProgramStatus(id: "", state: "blocked", app: "claude-code")]],
            titles: [Self.session: "claude at work"]
        )

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, snapshot)))

        #expect(Self.sounds(effects) == 0)
        #expect(state.workspaces[0].tabs[0].attention == .needsInput)
        #expect(state.workspaces[0].tabs[0].title == "claude at work")
    }

    /// The status a catalog's tab's own stream reports is not taken: the agent's is.
    @Test func theStreamsStatusIsNotTakenForACatalogsTab() {
        var state = CatalogWindowSamples.mirrored()

        let effects = workspacesReduce(
            state: &state,
            action: .tabs(.terminal(tabID(1, 1), .programStatusChanged(.claudeCode(.blocked))), in: 1)
        )

        #expect(Self.sounds(effects) == 0)
        #expect(state.workspaces[0].tabs[0].status == nil)
        #expect(!effects.contains { if case .tabs(.findClaudeSession) = $0 { true } else { false } })
    }

    /// Where a tab's name comes from decides who keeps the name of a short command
    /// off it. A tab the window is attached to, selected or not, has its titles from
    /// its own session, which the window holds a moment before it shows them
    /// (`TitleSettle`): what its agent tells of its title is not taken. A tab the
    /// window is not attached to, as every tab it has not shown since it was opened,
    /// in the same window or another, takes its agent's title as it is told, at
    /// once: there the session's holder is the one that tells no name that did not
    /// hold (`SessionServer`).
    @Test func attachedTabTakesNoTitleFromItsAgentSelectedOrNotAndOneThatIsNotAttachedTakesItAtOnce() throws {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())
        let attached = state.workspaces[0].tabs[0].id
        let other = try #require(state.workspaces.last?.id)
        let named = CatalogEvent.status([:], titles: [Self.session: "ls"])

        #expect(state.workspaces[0].id != other)

        workspacesReduce(state: &state, action: .tabs(.terminal(attached, .attached(title: nil, status: nil)), in: attached.workspace))
        workspacesReduce(state: &state, action: .selectWorkspace(attached.workspace))
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, named)))

        #expect(state.workspaces[0].tabs[0].title == nil)

        // Another workspace is selected: the tab is not shown, and still attached.
        workspacesReduce(state: &state, action: .selectWorkspace(other))
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, named)))

        #expect(state.selection == other)
        #expect(state.workspaces[0].tabs[0].relay?.phase.isConnected == true)
        #expect(state.workspaces[0].tabs[0].title == nil)

        // Not attached: the agent's title, as it is told.
        state.workspaces[0].tabs[0].relay?.phase = .unattached
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .status([:], titles: [Self.session: "make"]))))

        #expect(state.workspaces[0].tabs[0].title == "make")
    }

    /// A tab that is not attached has the agent's title; a session that closed is
    /// forgotten with its reports.
    @Test func tabThatIsNotAttachedHasTheAgentsTitle() {
        var state = CatalogWindowSamples.mirrored()

        state.workspaces[0].tabs[0].relay?.phase = .unattached

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .status([:], titles: [Self.session: "vim"]))))

        #expect(state.workspaces[0].tabs[0].title == "vim")

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .status([:], titles: [Self.session: ""]))))

        #expect(state.workspaces[0].tabs[0].title == nil)
    }

    /// A tab that is told its shell's new folder while a command's title is still up
    /// goes from the command's name to the new folder when the title is taken down,
    /// without the folder from before in between: a tab the window is attached to,
    /// whose titles its own session tells, and one it is not, whose titles its agent
    /// tells. The test tells the folder first itself. That the two come in this order
    /// after a prompt is the session side's to keep, and is tested there, as far as it
    /// can be: the relay tells that the shell may be elsewhere before the title that
    /// came with it (`TerminalRelayTests`), and the holder its watchers before the
    /// title (`SessionServerWatchersTests`); that the agent's answer is in before the
    /// window passes the title on is a matter of time, which no test here holds.
    @Test(arguments: [true, false])
    func tabToldItsNewFolderBeforeItsTitleGoesShowsTheCommandAndThenTheNewFolder(isAttached: Bool) {
        var catalog = CatalogSamples.catalog(revision: 3)

        // A tab without a name of its own, which would be what it is called.
        catalog.sessions[0].name = nil

        var state = CatalogWindowSamples.mirrored(catalog)
        let tab = state.workspaces[0].tabs[0].id
        let command = "cd /private/tmp && make"

        func label() -> String {
            state.workspaces[0].label(of: tab, isNumbered: false)
        }

        func tell(directory: String) {
            let facts = CatalogEvent.facts([Self.session: CatalogFacts(directory: directory, executable: "/bin/zsh", pid: 7, atPrompt: true)])

            workspacesReduce(state: &state, action: .catalog(.told(.thisMac, facts)))
        }

        func tell(title: String) {
            if isAttached {
                workspacesReduce(state: &state, action: .tabs(.terminal(tab, .titleChanged(title)), in: tab.workspace))
            } else {
                workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .status([:], titles: [Self.session: title]))))
            }
        }

        if isAttached {
            workspacesReduce(state: &state, action: .tabs(.terminal(tab, .attached(title: nil, status: nil)), in: tab.workspace))
        }

        tell(directory: "/Users/me/work")

        let before = label()

        #expect(before.hasSuffix("work"))

        tell(title: command)

        #expect(label() == command)

        tell(directory: "/private/tmp")

        #expect(label() == command)

        tell(title: "")

        #expect(label() == "/private/tmp")
        #expect(label() != before)
    }

    /// A new tab starts where the agent says the selected tab's shell is, whatever
    /// the window's own session says.
    @Test func newTabStartsWhereTheAgentSaysTheShellIs() throws {
        var state = CatalogWindowSamples.mirrored()
        let facts = CatalogEvent.facts([Self.session: CatalogFacts(directory: "/private/tmp", executable: "/bin/zsh", pid: 7, atPrompt: true)])

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, facts)))

        #expect(state.workspaces[0].tabs[0].directory == "/private/tmp")

        let effects = workspacesReduce(state: &state, action: .tabs(.newTab, in: 1))
        let create = try #require(CatalogWindowSamples.sent(effects).first)

        #expect(create.ask == CatalogRequest.createWord)
        #expect(create.directory == "/private/tmp")
    }

    /// The question before closing names the program the agent says runs in front,
    /// for a tab attached or not; a shell at its prompt runs nothing.
    @Test func closingNamesWhatTheAgentSaysRuns() {
        var state = CatalogWindowSamples.mirrored()
        let sleeping = CatalogEvent.facts([Self.session: CatalogFacts(directory: "/tmp", executable: "/bin/sleep", pid: 7, atPrompt: false)])

        state.workspaces[0].tabs[0].relay?.phase = .unattached

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, sleeping)))

        let effects = workspacesReduce(state: &state, action: .workspace(1, .closeRequested))

        #expect(
            effects.contains(
                .closing(.checkRunningProcesses(.workspace(1), tabs: [tabID(1, 1)], unseen: [tabID(1, 1)], known: [tabID(1, 1): "sleep"]))
            )
        )

        #expect(state.programsInFront(of: [tabID(1, 1)]) == [tabID(1, 1): "sleep"])

        let prompt = CatalogEvent.facts([Self.session: CatalogFacts(directory: "/tmp", executable: "/bin/zsh", pid: 6, atPrompt: true)])

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, prompt)))

        let atPrompt: [WorkspaceTab.ID: String?] = [tabID(1, 1): String?.none]

        #expect(state.programsInFront(of: [tabID(1, 1)]) == atPrompt)
    }

    /// What the agent says runs comes before the tab's own session, and a tab it says
    /// nothing of, not shown yet, is taken to run a program.
    @Test func closingQuestionTakesWhatTheAgentSaysFirst() {
        let handler = ClosingHandler(questions: FakeCloseQuestions(), app: FakeAppTermination()) { _ in "zsh" }
        var told: [ClosingAction] = []

        handler.onAction = { told.append($0) }

        handler.execute(
            .checkRunningProcesses(
                .workspace(1),
                tabs: [tabID(1, 1), tabID(1, 2), tabID(1, 3), tabID(1, 4)],
                unseen: [tabID(1, 2), tabID(1, 3)],
                known: [tabID(1, 1): "sleep", tabID(1, 2): String?.none]
            )
        )

        #expect(
            told == [
                .runningProcessesChecked(target: .workspace(1), processNames: ["sleep", "zsh", "a program in a tab that was not shown yet"]),
            ]
        )
    }

    /// A program in front that the agent cannot name is still asked about.
    @Test func programTheAgentCannotNameIsAskedAbout() {
        var state = CatalogWindowSamples.mirrored()
        let unnamed = CatalogEvent.facts([Self.session: CatalogFacts(directory: "/tmp", pid: 7, atPrompt: false)])

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, unnamed)))

        #expect(state.programsInFront(of: [tabID(1, 1)]) == [tabID(1, 1): "a program"])
    }

    /// What the agent tells after the window subscribed again, before the answer,
    /// happened while it did not hear: no sound.
    @Test func replayedStatusMakesNoSound() {
        var state = CatalogWindowSamples.mirrored()

        state.isWindowActive = false
        state.catalog.machines[.thisMac]?.subscription = 9

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("blocked"))))

        #expect(Self.sounds(effects) == 0)
        #expect(state.workspaces[0].tabs[0].attention == .needsInput)
    }

    /// A tab taken back from another Zutto keeps what its agent reported, and what
    /// the person had seen of it: the agent tells a status again only when it changes.
    @Test func tabTakenBackKeepsWhatItsAgentReported() {
        var state = CatalogWindowSamples.mirrored()

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("done", app: "claude-code"))))
        state.workspaces[0].tabs[0].outcomeWasSeen = true
        state.workspaces[0].tabs[0].relay?.phase = .lost(.replaced)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .reconnect), in: 1))

        #expect(Self.sounds(effects) == 0)
        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)
        #expect(state.workspaces[0].tabs[0].status == ProgramStatus(program: "claude-code", activity: .done))
        #expect(state.workspaces[0].tabs[0].isRunningClaudeCode)
        #expect(state.workspaces[0].tabs[0].outcomeWasSeen)
        #expect(state.workspaces[0].tabs[0].attention == nil)
    }

    /// A taken tab whose program finished while nobody looked still asks for
    /// attention once it is freed, because no window shows its session any more, or
    /// taken back: no report brings the mark back.
    @Test(arguments: [true, false])
    func takenTabKeepsAnOutcomeNobodySaw(takenBack: Bool) {
        var state = CatalogWindowSamples.mirrored()

        state.isWindowActive = false
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, Self.status("done", app: "claude-code"))))
        state.workspaces[0].tabs[0].relay?.phase = .lost(.replaced)

        let freed: WorkspacesAction = takenBack
            ? .tabs(.tab(tabID(1, 1), .reconnect), in: 1)
            : .catalog(.told(.thisMac, .status([:], windows: [Self.session: ""])))
        let effects = workspacesReduce(state: &state, action: freed)

        #expect(Self.sounds(effects) == 0)
        #expect(state.workspaces[0].tabs[0].relay?.phase == .rejoining)
        #expect(!state.workspaces[0].tabs[0].outcomeWasSeen)
        #expect(state.workspaces[0].tabs[0].attention == .finished)
    }

    /// With the setting that brings Claude Code sessions back turned off, this Mac's
    /// agent is told so, and a restart carries no `resume` of its own.
    @Test func theSettingOffIsToldToTheAgentAndNotOnRestarts() {
        var catalog = CatalogSamples.catalog(revision: 3)

        catalog.sessions[0].state = .ended

        var state = CatalogWindowSamples.connected()

        state.config = Config(values: ["tab-restore-claude-code-session": ["false"]])

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))

        let ready = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .done(id: 1, revision: 3))))

        #expect(CatalogWindowSamples.sent(ready).first { $0.ask == CatalogRequest.settingsWord }?.settings == CatalogSettings(resumeClaude: false, shellIntegration: "detect", restorePrograms: []))

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .startAgain), in: 1))

        #expect(CatalogWindowSamples.sent(effects).first { $0.ask == CatalogRequest.restartWord }?.resume == nil)
    }
}
