//
//  WorkspacesCatalogRenewingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// "Restart Sessions From Before the Update…" in the window
/// (`WorkspacesState+CatalogRenewing`): shown while this Mac's agent tells a session
/// as `outdated`, one question about those tabs alone, a yes that asks this Mac's
/// agent `restart` with `outdated`, the tab that says its session is on its way back,
/// and the copies' clean-up once the last of them is restarted.
struct WorkspacesCatalogRenewingTests {
    private static let build = CatalogSamples.sessionID
    private static let test = CatalogWindowSamples.testID
    private static let shell = CatalogWindowSamples.shellID

    private static func facts(outdated: Bool?) -> CatalogFacts {
        CatalogFacts(executable: "/bin/zsh", atPrompt: true, outdated: outdated)
    }

    /// This Mac's catalog of two workspaces mirrored, its agent telling these
    /// sessions as `outdated`.
    private static func window(outdated: [String] = [build, test]) -> WorkspacesState {
        var state = CatalogWindowSamples.mirrored(CatalogWindowSamples.twoWorkspaces())
        let told = Dictionary(uniqueKeysWithValues: [build, test, shell].map { ($0, facts(outdated: outdated.contains($0) ? true : nil)) })

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts(told))))

        return state
    }

    /// The tab of a session.
    private static func tab(of session: String, in state: WorkspacesState) -> WorkspaceTab.ID? {
        state.allTabs.first { $0.relay?.session?.name == session }?.id
    }

    /// The session's event, as the agent tells it.
    private static func told(_ word: String, _ id: String, endedAs reason: CatalogEndReason? = nil, in state: WorkspacesState, revision: Int) -> WorkspacesAction {
        var session = state.catalog.machines[.thisMac]?.mirror?.session(id) ?? CatalogSamples.session

        session.state = reason == nil ? .running : .ended
        session.endReason = reason

        return .catalog(.told(.thisMac, .session(word, session, revision: revision)))
    }

    private static let cleanUp = WorkspacesEffect.daemon(.cleanUp(keepsLoginJob: true))

    @Test func outdatedAndRenewingSessionsAreReadFromTheFactsAndTheMirror() throws {
        var state = Self.window()
        let known = try #require(state.catalog.machines[.thisMac])

        #expect(known.outdatedSessions.map(\.id) == [Self.build, Self.test])
        #expect(known.renewingSessions.isEmpty)

        workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))

        #expect(state.catalog.machines[.thisMac]?.outdatedSessions.map(\.id) == [Self.test])
        #expect(state.catalog.machines[.thisMac]?.renewingSessions.map(\.id) == [Self.build])
        #expect(state.catalog.machines[.thisMac]?.sessionsLeftFromBeforeAnUpdate == [Self.build, Self.test])

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([Self.test: CatalogFacts()]))))

        #expect(state.catalog.machines[.thisMac]?.facts[Self.test] == nil)
        #expect(state.catalog.machines[.thisMac]?.outdatedSessions.isEmpty == true)
    }

    /// The command asks about the tabs of the outdated sessions alone, with what the
    /// agent says runs in front of them, whatever runs.
    @Test func theCommandAsksAboutTheOutdatedTabsAlone() throws {
        var state = Self.window()
        let tabs = try [Self.build, Self.test].map { try #require(Self.tab(of: $0, in: state)) }
        let target = CloseTarget.renewal(tabs: tabs, others: true, resumesClaude: true, programs: [])
        let known: [WorkspaceTab.ID: String?] = tabs.reduce(into: [:]) { $0[$1] = .some(nil) }

        #expect(state.showsRenewSessionsCommand)
        #expect(AppCommand.renewSessions.isEnabled(in: state))

        expect(command: .renewSessions, on: &state, effects: [.closing(.checkRunningProcesses(target, tabs: tabs, unseen: state.unseenCatalogTabs(tabs), known: known))])
    }

    @Test func aYesAsksThisMacsAgentToRestartTheOutdatedSessions() throws {
        var state = Self.window(outdated: [Self.build])
        let target = CloseTarget.renewal(tabs: [try #require(Self.tab(of: Self.build, in: state))], others: true, resumesClaude: true, programs: [])

        workspacesReduce(state: &state, action: .renewSessionsRequested)
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: target, processNames: [])))

        let effects = workspacesReduce(state: &state, action: .closing(.confirmed))

        #expect(effects == [.catalog(.send(.thisMac, .restartOutdated(id: 2)))])
        #expect(state.catalog.machines[.thisMac]?.pending[2] == .restartOutdated(id: 2))
        #expect(state.catalog.machines[.thisMac]?.view == state.catalog.machines[.thisMac]?.mirror)
        #expect(!state.canRenewSessions)
        #expect(state.closing.confirmation == nil)
    }

    /// A yes when the sessions from before an update are no longer those of the tabs
    /// asked about, as when a newer agent took the catalog over meanwhile, asks
    /// nothing.
    @Test func aYesAfterTheOutdatedTabsChangedAsksNothing() throws {
        var state = Self.window(outdated: [Self.build, Self.test])
        let target = CloseTarget.renewal(tabs: [try #require(Self.tab(of: Self.build, in: state))], others: true, resumesClaude: true, programs: [])

        state.closing.confirmation = CloseConfirmation(target: target, processNames: [])

        let effects = workspacesReduce(state: &state, action: .closing(.confirmed))

        #expect(effects.isEmpty)
        #expect(state.catalog.machines[.thisMac]?.pending.isEmpty == true)
        #expect(state.closing.confirmation == nil)
    }

    /// A request to start them again that the agent left unanswered, as one that
    /// hands over does, is dropped on the next connection, not asked of the next
    /// agent; what else was asked is asked again.
    @Test func aRenewalLeftUnansweredIsNotAskedOfTheNextAgent() {
        var state = Self.window()

        state.catalog.machines[.thisMac]?.pending[2] = .restartOutdated(id: 2)
        state.catalog.machines[.thisMac]?.pending[3] = .ping(id: 3)

        let effects = workspacesReduce(state: &state, action: .catalog(.connected(.thisMac, seed: CatalogWindowSamples.seed, build: .tests)))
        let sent = CatalogWindowSamples.sent(effects)

        #expect(!sent.contains(.restartOutdated(id: 2)))
        #expect(sent.contains(.ping(id: 3)))
        #expect(state.catalog.machines[.thisMac]?.pending.keys.sorted() == [3])
        #expect(state.canRenewSessions)
    }

    @Test func aNoChangesNothing() throws {
        var state = Self.window()
        let tabs = try [Self.build, Self.test].map { try #require(Self.tab(of: $0, in: state)) }
        let target = CloseTarget.renewal(tabs: tabs, others: true, resumesClaude: true, programs: [])

        workspacesReduce(state: &state, action: .renewSessionsRequested)
        workspacesReduce(state: &state, action: .closing(.runningProcessesChecked(target: target, processNames: ["sleep"])))

        let effects = workspacesReduce(state: &state, action: .closing(.cancelled))

        #expect(effects.isEmpty)
        #expect(state == Self.window())
    }

    /// The setting off is said in the question.
    @Test func theQuestionSaysWhetherClaudeCodeIsBroughtBack() {
        var state = Self.window(outdated: [Self.build, Self.test, Self.shell])

        workspacesReduce(state: &state, action: .config(.loaded(Config(values: ["tab-restore-claude-code-session": ["false"]]))))

        let effects = workspacesReduce(state: &state, action: .renewSessionsRequested)

        #expect(effects.contains { effect in
            if case .closing(.checkRunningProcesses(.renewal(let tabs, false, false, _), _, _, _)) = effect { tabs.count == 3 } else { false }
        })
    }

    /// When the command cannot be used: one change at a time to a window where it can.
    @Test(arguments: 0..<7)
    func theCommandWaitsUntilItCanBeUsed(change index: Int) {
        var state = Self.window()

        #expect(state.canRenewSessions)

        switch index {
        case 0: state.catalog.machines[.thisMac]?.phase = .connecting
        case 1: state = Self.window(outdated: [])
        case 2: state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["top"])
        case 3: state.endingEverything = .findingLeftovers
        case 4: state.catalog.machines[.thisMac]?.pending[9] = .restartOutdated(id: 9)
        case 5: workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))
        default: state.closing.isQuitting = true
        }

        #expect(!state.canRenewSessions)
        #expect(!AppCommand.renewSessions.isEnabled(in: state))
        #expect(workspacesReduce(state: &state, action: .renewSessionsRequested).isEmpty)
    }

    /// A machine in the list whose agent tells an outdated session offers nothing:
    /// the command is this Mac's alone.
    @Test func anOutdatedSessionOfAMachineInTheListChangesNothing() {
        var state = Self.window(outdated: [])
        var work = MachineCatalog()

        work.phase = .ready
        work.mirror = CatalogSamples.catalog(revision: 3)
        work.facts = [Self.build: Self.facts(outdated: true)]
        state.catalog.machines[.machine("Work")] = work

        #expect(!state.showsRenewSessionsCommand)
        #expect(!state.canRenewSessions)
        #expect(workspacesReduce(state: &state, action: .renewSessionsRequested).isEmpty)
    }

    /// The window after the last session from before an update was ended as
    /// `renewing` and restarted, its facts as the agent told them before.
    private static func restarted() -> WorkspacesState {
        var state = Self.window(outdated: [Self.build])

        workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))
        workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionRestartedWord, Self.build, in: state, revision: 5))

        return state
    }

    /// The agent's look at the restarted session, which says it is no longer
    /// outdated.
    private static let lookAfterTheRestart = WorkspacesAction.catalog(.told(.thisMac, .facts([build: facts(outdated: nil)])))

    /// The last session from before an update ended to be started again: the copy
    /// is still in use.
    @Test func endingTheLastOneAsRenewingCleansNothingUp() {
        var state = Self.window(outdated: [Self.build])

        let effects = workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))

        #expect(!effects.contains(Self.cleanUp))
    }

    /// Restarted, while the facts told before still say it is outdated: nothing yet.
    @Test func itsRestartBeforeTheAgentsLookCleansNothingUp() {
        var state = Self.window(outdated: [Self.build])

        workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))

        let effects = workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionRestartedWord, Self.build, in: state, revision: 5))

        #expect(!effects.contains(Self.cleanUp))
    }

    /// The look that says the last one is no longer outdated cleans the copies up,
    /// once.
    @Test func theLookThatSaysTheLastOneIsNoLongerOutdatedCleansUp() {
        var state = Self.restarted()

        let effects = workspacesReduce(state: &state, action: Self.lookAfterTheRestart)

        #expect(effects.filter { $0 == Self.cleanUp }.count == 1)
        #expect(!state.showsRenewSessionsCommand)
    }

    /// A look after the clean-up cleans nothing up again.
    @Test func aLookAfterTheCleanUpCleansNothingUp() {
        var state = Self.restarted()

        workspacesReduce(state: &state, action: Self.lookAfterTheRestart)

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([Self.build: CatalogFacts(executable: "/bin/sleep", atPrompt: false)]))))

        #expect(!effects.contains(Self.cleanUp))
    }

    /// The last session from before an update was slow to end: the agent's look
    /// found it ended, so it is restarted with no facts, and the sessions from before
    /// an update are none from then on. The look after the restart, which says it is
    /// no longer outdated, cleans the copies up, once.
    @Test func theLookAfterTheRestartOfASlowLastOneCleansUp() {
        var state = Self.window(outdated: [Self.build, Self.test])
        var cleanUps = 0

        func reduce(_ action: WorkspacesAction) {
            cleanUps += workspacesReduce(state: &state, action: action).filter { $0 == Self.cleanUp }.count
        }

        reduce(Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))
        reduce(Self.told(CatalogEvent.sessionRestartedWord, Self.build, in: state, revision: 5))
        reduce(.catalog(.told(.thisMac, .facts([Self.build: Self.facts(outdated: nil)]))))
        reduce(Self.told(CatalogEvent.sessionEndedWord, Self.test, endedAs: .renewing, in: state, revision: 6))
        reduce(.catalog(.told(.thisMac, .facts([Self.test: CatalogFacts()]))))
        reduce(Self.told(CatalogEvent.sessionRestartedWord, Self.test, in: state, revision: 7))

        #expect(state.catalog.machines[.thisMac]?.sessionsLeftFromBeforeAnUpdate.isEmpty == true)
        #expect(cleanUps == 0)

        reduce(.catalog(.told(.thisMac, .facts([Self.test: Self.facts(outdated: nil)]))))

        #expect(cleanUps == 1)

        reduce(.catalog(.told(.thisMac, .facts([Self.test: CatalogFacts(executable: "/bin/sleep", atPrompt: false)]))))

        #expect(cleanUps == 1)
    }

    /// Facts that no longer name the last session from before an update, as a new
    /// agent tells them before its first look, say nothing of it: nothing is
    /// cleaned up, nor when its first look says it is still outdated.
    @Test func factsThatSayNothingOfTheLastOneCleanNothingUp() {
        var state = Self.window(outdated: [Self.build])

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([Self.build: CatalogFacts()]))))

        #expect(state.catalog.machines[.thisMac]?.outdatedSessions.isEmpty == true)
        #expect(!effects.contains(Self.cleanUp))

        let look = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([Self.build: Self.facts(outdated: true)]))))

        #expect(!look.contains(Self.cleanUp))
    }

    /// The last session from before an update closed: the copies are cleaned up.
    @Test func theLastOneClosingCleansUp() {
        var state = Self.window(outdated: [Self.build])

        let effects = workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionClosedWord, Self.build, in: state, revision: 4))

        #expect(effects.filter { $0 == Self.cleanUp }.count == 1)
    }

    /// While every session is being ended, nothing is cleaned up.
    @Test func nothingIsCleanedUpWhileEverySessionIsEnded() {
        var state = Self.window(outdated: [Self.build])

        state.endingEverything = .findingLeftovers

        let effects = workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionClosedWord, Self.build, in: state, revision: 4))

        #expect(!effects.contains(Self.cleanUp))
    }

    /// A window with no session from before an update cleans nothing up.
    @Test func withoutOutdatedSessionsNothingIsCleanedUp() {
        var state = Self.window(outdated: [])

        let looked = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .facts([Self.build: Self.facts(outdated: nil)]))))
        let ended = workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .lost, in: state, revision: 4))

        #expect(!looked.contains(Self.cleanUp))
        #expect(!ended.contains(Self.cleanUp))
    }

    /// The tab in front whose session the agent ends to start it again says so, and
    /// takes it again once it is restarted, whether it was attached or not.
    @Test(arguments: [false, true])
    func theTabInFrontSaysItsSessionIsOnItsWayBackAndTakesItAgain(wasAttached: Bool) throws {
        var state = Self.window(outdated: [Self.build])
        let tab = try #require(Self.tab(of: Self.build, in: state))

        workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionEndedWord, Self.build, endedAs: .renewing, in: state, revision: 4))

        // An attached tab lost its connection with the old holder; one that was not
        // waits.
        state.workspaces[0].tabs[0].relay?.phase = wasAttached ? .lost(.sessionEnded) : .unattached

        #expect(state.focusedTab.flatMap(state.endedTab(for:)) == EndedTab(tab: tab, reason: .renewing))
        #expect(state.focusedTab.flatMap(state.endedTab(for:))?.text == "This tab's session was ended to be started again under the newest Zutto Agent. If it stays like this, Start Again starts it.")

        let effects = workspacesReduce(state: &state, action: Self.told(CatalogEvent.sessionRestartedWord, Self.build, in: state, revision: 5))

        #expect(effects.contains(.tabs(.rejoinSession(tab, CatalogWindowSamples.session, on: .thisMac))))
        #expect(state.focusedTab.flatMap(state.endedTab(for:)) == nil)
    }
}
