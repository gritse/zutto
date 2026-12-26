//
//  RealChangesTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// The changes for real: the engine's public interface against Zutto's own agent,
/// built from this checkout, behind an `sshd` of the test's own (`RealAgent`). What
/// the agent made of a change is read from what it told, and for a session from the
/// process that holds it: a tab that was closed has no holder any more, and one
/// that was to survive has the holder it had.
///
/// Closing comes first: it is the one change that can end somebody's work.
///
/// They run only when `ZUTTO_ENGINE_AGENT` names the program to test with, as
/// `RealAgentTests` do.
@MainActor
@Suite(.serialized, .enabled(if: RealAgent.program != nil, "ZUTTO_ENGINE_AGENT names no zutto-session to test against"), .timeLimit(.minutes(4)))
struct RealChangesTests {
    private let made: RealAgent

    init() async throws {
        made = try await RealAgent()
    }

    private var store: ZuttoStore {
        made.store
    }

    private var machine: Machine {
        made.machine
    }

    /// What the agent told of its catalog.
    private var told: Catalog? {
        store.state.catalog?.machines[machine.id.catalog]?.mirror
    }

    /// Whether nothing the person asked is awaited any more.
    private var isSettled: Bool {
        store.state.changes.asked.isEmpty
    }

    /// A workspace with so many tabs, made by the phone, each running in a holder
    /// of its own.
    private func workspace(tabs count: Int) async throws -> (workspace: Workspace, tabs: [WorkspaceTab]) {
        let first = try #require(store.newWorkspace(on: machine.id))
        let tab = try #require(store.tab(first))
        let workspace = try #require(store.workspace(tab.workspace))
        var tabs = [tab]

        for _ in 1..<max(count, 1) {
            let id = try #require(store.newTab(in: workspace.id))

            tabs.append(try #require(store.tab(id)))
        }

        #expect(await made.eventually { isSettled && tabs.allSatisfy { $0.phase == .running } })
        #expect(await made.eventually { tabs.allSatisfy { made.holders(of: $0.id.session).count == 1 } })
        #expect(store.failedChanges == nil)

        return (workspace, tabs)
    }

    /// The one process that holds a tab's session, or `nil`.
    private func holder(of tab: WorkspaceTab) -> pid_t? {
        made.holders(of: tab.id.session).first
    }

    /// What the agent answered another Zutto's request of this number.
    private func answer(to request: Int, in lines: AsyncStream<AgentLine>) async -> CatalogReply? {
        for await line in lines {
            if case .reply(let reply) = line, reply.id == request {
                return reply
            }
        }

        return nil
    }

    /// The machine's connection is cut on the machine's side, as when its network
    /// goes, and the machine is connected again, with nothing awaited.
    private func connectedAgain() async {
        #expect(await made.eventually(within: .seconds(90)) { machine.standing == .connected && isSettled })
    }

    // MARK: Closing

    /// A tab another Zutto opens in a workspace while the question about it stands
    /// survives the closing, and the workspace with it: its holder is the one it
    /// had, and the tabs the person was shown have none any more.
    @Test func aTabAnotherZuttoOpenedMeanwhileSurvivesTheClosing() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 2)
        let question = try #require(store.closingQuestion(for: work.id))

        #expect(question.tabs.map(\.id) == tabs.map(\.id))
        #expect(question.workspace?.id == work.id)
        #expect(question.needsAsking)

        let other = try await made.anotherZutto()
        let theirs = UUID().uuidString

        other.channel.send(.create(id: 1, session: theirs, in: work.id.inCatalog))

        #expect(await made.eventually { work.tabs.count == 3 && made.holders(of: theirs).count == 1 })

        let theirHolder = made.holders(of: theirs)

        store.close(question)

        // Shown at once: the two tabs are gone, the other Zutto's tab and the workspace stay.
        #expect(work.tabs.map { $0.id.session } == [theirs])
        #expect(store.workspace(work.id) === work)

        #expect(await made.eventually { isSettled })
        #expect(await made.eventually { tabs.allSatisfy { made.holders(of: $0.id.session).isEmpty } })
        #expect(made.holders(of: theirs) == theirHolder)
        #expect(told?.sessions.map(\.id) == [theirs])
        #expect(told?.workspace(work.id.inCatalog) != nil)
        #expect(work.tabs.map { $0.id.session } == [theirs])
        #expect(store.failedChanges == nil)

        other.channel.disconnect()
        await made.end()
    }

    /// The same when the other Zutto's tab comes in the very moment of the closing,
    /// of which the phone has not heard: whichever the agent takes first, a tab it
    /// made is never closed by the phone.
    @Test func aTabThatComesInTheMomentOfTheClosingIsNeverClosed() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 2)
        let question = try #require(store.closingQuestion(for: work.id))
        let other = try await made.anotherZutto()
        let theirs = UUID().uuidString

        other.channel.send(.create(id: 1, session: theirs, in: work.id.inCatalog))
        store.close(question)

        let reply = await answer(to: 1, in: other.lines)

        #expect(await made.eventually { isSettled })
        #expect(await made.eventually { tabs.allSatisfy { made.holders(of: $0.id.session).isEmpty } })
        #expect(store.failedChanges == nil)

        if reply?.status == SessionExitStatus.done {
            // The agent made it before it came to the workspace: both are there.
            #expect(await made.eventually { told?.sessions.map(\.id) == [theirs] })
            #expect(told?.workspace(work.id.inCatalog) != nil)
            #expect(await made.eventually { made.holders(of: theirs).count == 1 })
            #expect(await made.eventually { store.workspace(work.id)?.tabs.map { $0.id.session } == [theirs] })
        } else {
            // The agent closed the empty workspace first, and refused the tab for want of it.
            #expect(await made.eventually { told?.workspace(work.id.inCatalog) == nil })
            #expect(told?.sessions.isEmpty == true)
        }

        other.channel.disconnect()
        await made.end()
    }

    /// A tab another Zutto moves to another workspace while the question about its
    /// workspace stands is not closed: it runs on where it is, in the holder it
    /// had, and the workspace that was asked about closes without it.
    @Test func aTabMovedAwayWhileTheQuestionStoodRunsOn() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 2)
        let (play, _) = try await workspace(tabs: 1)
        let question = try #require(store.closingQuestion(for: work.id))
        let moved = tabs[1]
        let itsHolder = holder(of: moved)
        let other = try await made.anotherZutto()

        other.channel.send(.move(id: 1, workspace: play.id.inCatalog, session: moved.id.session, to: 1))

        #expect(await made.eventually { moved.workspace == play.id })

        store.close(question)

        #expect(store.workspace(work.id) == nil)
        #expect(play.tabs.count == 2)

        #expect(await made.eventually { isSettled })
        #expect(await made.eventually { holder(of: tabs[0]) == nil })
        #expect(holder(of: moved) == itsHolder)
        #expect(itsHolder != nil)
        #expect(told?.workspace(work.id.inCatalog) == nil)
        #expect(told?.sessions(in: play.id.inCatalog).count == 2)
        #expect(store.tab(moved.id) === moved)
        #expect(store.failedChanges == nil)

        other.channel.disconnect()
        await made.end()
    }

    /// A close asked again after a reconnection closes what it named and nothing
    /// else: once with the connection cut before the request left, so that it is
    /// asked of the agent only afterwards, and once with it cut right behind the
    /// tap, so that the agent may have it twice.
    @Test func aCloseAskedAgainAfterAReconnectionClosesNothingElse() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 3)
        let staying = tabs[2]
        let itsHolder = holder(of: staying)

        // The connection is gone, of which the phone has not heard, and the person closes a tab.
        let first = try #require(store.closingQuestion(for: tabs[0].id))

        made.sshd.signalConnections(SIGKILL)
        store.close(first)

        #expect(store.tab(tabs[0].id) == nil)

        await connectedAgain()

        #expect(await made.eventually { holder(of: tabs[0]) == nil })
        #expect(store.failedChanges == nil)
        #expect(work.tabs.map(\.id) == [tabs[1].id, tabs[2].id])

        // The person closes a tab, and the connection goes right behind it.
        let second = try #require(store.closingQuestion(for: tabs[1].id))

        store.close(second)
        made.sshd.signalConnections(SIGKILL)

        await connectedAgain()

        #expect(await made.eventually { holder(of: tabs[1]) == nil })
        #expect(store.failedChanges == nil)
        #expect(work.tabs.map(\.id) == [staying.id])
        #expect(told?.sessions.map(\.id) == [staying.id.session])
        #expect(told?.workspace(work.id.inCatalog) != nil)
        #expect(holder(of: staying) == itsHolder)
        #expect(itsHolder != nil)

        await made.end()
    }

    /// The last tab takes its workspace along, and a workspace is closed with its
    /// tabs: no holder is left of either.
    @Test func theLastTabAndAWholeWorkspaceAreClosed() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 1)
        let (play, more) = try await workspace(tabs: 2)
        let last = try #require(store.closingQuestion(for: tabs[0].id))

        #expect(last.workspace == ClosingQuestion.WorkspaceEntry(id: work.id, label: work.label))

        store.close(last)

        #expect(store.workspace(work.id) == nil)
        #expect(await made.eventually { told?.workspace(work.id.inCatalog) == nil && holder(of: tabs[0]) == nil })

        let whole = try #require(store.closingQuestion(for: play.id))

        #expect(whole.tabs.map(\.id) == more.map(\.id))

        store.close(whole)

        #expect(machine.items == [])
        #expect(await made.eventually { isSettled && told?.workspaces.isEmpty == true && told?.sessions.isEmpty == true })
        #expect(await made.eventually { more.allSatisfy { holder(of: $0) == nil } })
        #expect(store.failedChanges == nil)

        await made.end()
    }

    // MARK: Each change

    /// Every other change, made on the machine as it was asked: a workspace with
    /// its tab, a tab in a directory, names, tabs moved in their workspace and to
    /// another, a workspace moved, and an ended session started again.
    @Test func eachChangeIsMadeOnTheMachine() async throws {
        try await made.connect()

        #expect(machine.takesChanges)

        let (work, tabs) = try await workspace(tabs: 1)
        let first = tabs[0]

        #expect(told?.workspace(work.id.inCatalog)?.number == 1)
        #expect(work.takesChanges && first.takesChanges)

        // A tab in a directory.
        let id = try #require(store.newTab(in: work.id, startingIn: "/tmp"))
        let second = try #require(store.tab(id))

        #expect(second.phase == .starting)
        #expect(await made.eventually { second.phase == .running && isSettled })
        #expect(told?.session(id.session)?.directory == "/tmp")
        #expect(await made.eventually { second.directory?.hasSuffix("/tmp") == true })

        // Names, and the automatic one again.
        store.rename(first.id, to: " tests ")
        store.rename(work.id, to: "Work")

        #expect(first.label == "tests" && work.label == "Work")
        #expect(await made.eventually { isSettled })
        #expect(told?.session(first.id.session)?.name == "tests")
        #expect(told?.workspace(work.id.inCatalog)?.name == "Work")

        store.rename(first.id, to: "")

        #expect(await made.eventually { isSettled && told?.session(first.id.session)?.name == nil })
        #expect(first.name == nil)

        // A tab moved within its workspace, and to another one.
        store.move([second.id], before: first.id, in: work.id)

        #expect(work.tabs == [second, first])
        #expect(await made.eventually { isSettled })
        #expect(told?.sessions(in: work.id.inCatalog).map(\.id) == [second.id.session, first.id.session])

        let (play, others) = try await workspace(tabs: 1)

        #expect(told?.workspace(play.id.inCatalog)?.number == 2)

        store.move([first.id], before: others[0].id, in: play.id)

        #expect(play.tabs == [first, others[0]])
        #expect(first.workspace == play.id)
        #expect(await made.eventually { isSettled })
        #expect(told?.sessions(in: play.id.inCatalog).map(\.id) == [first.id.session, others[0].id.session])

        // A workspace moved before another.
        store.move([.workspace(play.id)], before: .workspace(work.id), in: .topLevel(of: machine.id))

        #expect(machine.items == [.workspace(play), .workspace(work)])
        #expect(await made.eventually { isSettled })
        #expect(told?.workspaces.map(\.id) == [play.id.inCatalog, work.id.inCatalog])

        // A session that ended is started again, in a holder of its own.
        let before = try #require(holder(of: second))

        kill(before, SIGKILL)

        #expect(await made.eventually { second.phase == .ended(.lost) })

        store.startAgain(second.id)

        #expect(second.phase == .starting)
        #expect(await made.eventually { second.phase == .running && isSettled })
        #expect(await made.eventually { holder(of: second) != nil })
        #expect(holder(of: second) != before)

        #expect(store.failedChanges == nil)
        #expect(store.state.changes == ChangesState())

        await made.end()
    }

    // MARK: Refused

    /// The 129th workspace: the agent refuses it, and its tab for want of it. One
    /// notice, with the agent's words, and the list is as the machine has it.
    @Test func aWorkspaceTheAgentRefusesIsOneNotice() async throws {
        try await made.connect()

        let other = try await made.anotherZutto()

        for number in 1...CatalogLimits.workspaces {
            other.channel.send(.create(id: number, CatalogWorkspace(id: UUID().uuidString, number: number)))
        }

        #expect(await made.eventually { machine.workspaces?.count == CatalogLimits.workspaces })

        let id = try #require(store.newWorkspace(on: machine.id))

        #expect(await made.eventually { store.failedChanges != nil && isSettled })

        let failed = try #require(store.failedChanges)

        #expect(failed.changes.count == 1)
        #expect(failed.changes.first?.what == .newWorkspace)
        #expect(failed.changes.first?.why == .refused(said: "a catalog has at most \(CatalogLimits.workspaces) workspaces"))
        #expect(store.tab(id) == nil)
        #expect(store.terminal(for: id).cover == .gone)
        #expect(await made.eventually { machine.workspaces?.count == CatalogLimits.workspaces })
        #expect(told?.sessions.isEmpty == true)

        other.channel.disconnect()
        await made.end()
    }

    /// A session whose holder cannot start: the agent has made the tab by then, and
    /// keeps it, ended. The phone says a start that failed, about that tab, and the
    /// tab is in the list, to be started again.
    @Test func aTabWhoseHolderDoesNotStartIsThereAndSaidAsAFailedStart() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 1)

        // No holder can make its socket: the folder the sessions' sockets are in takes none.
        let socket = try #require(told?.session(tabs[0].id.session)?.socket)
        let folder = URL(filePath: socket).deletingLastPathComponent().path
        let before = try #require(try FileManager.default.attributesOfItem(atPath: folder)[.posixPermissions] as? NSNumber)

        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder)

        let id = try #require(store.newTab(in: work.id))
        let tab = try #require(store.tab(id))

        #expect(await made.eventually(within: .seconds(60)) { store.failedChanges != nil && isSettled })

        try FileManager.default.setAttributes([.posixPermissions: before], ofItemAtPath: folder)

        let failed = try #require(store.failedChanges?.changes.first)

        #expect(store.failedChanges?.changes.count == 1)
        #expect(failed.what == .start)
        #expect(failed.label == tab.label)

        guard case .refused(let said) = failed.why else {
            Issue.record("the start did not fail with the agent's words: \(failed.why)")

            return
        }

        #expect(!said.isEmpty)
        #expect(store.tab(id) === tab)
        #expect(work.tabs == [tabs[0], tab])
        #expect(told?.session(id.session)?.state == .ended)
        #expect(made.holders(of: id.session).isEmpty)

        guard case .ended = tab.phase else {
            Issue.record("the tab is not ended: \(tab.phase)")

            return
        }

        // Started again now that a holder can start, it runs.
        store.failedChanges = nil
        store.startAgain(id)

        #expect(await made.eventually { tab.phase == .running && isSettled })
        #expect(made.holders(of: id.session).count == 1)
        #expect(store.failedChanges == nil)

        await made.end()
    }

    // MARK: No answer

    /// The connection is cut before the answer: the change is shown on, asked again
    /// once the machine is back, and made, with no notice.
    @Test func aChangeCutBeforeItsAnswerIsAskedAgainAndMade() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 1)
        let tab = tabs[0]

        // Cut before the request left.
        made.sshd.signalConnections(SIGKILL)
        store.rename(tab.id, to: "kept")

        #expect(tab.label == "kept")

        await connectedAgain()

        #expect(tab.label == "kept")
        #expect(told?.session(tab.id.session)?.name == "kept")

        // Cut right behind the tap.
        let id = try #require(store.newTab(in: work.id))

        made.sshd.signalConnections(SIGKILL)

        await connectedAgain()

        let second = try #require(store.tab(id))

        #expect(await made.eventually { second.phase == .running })
        #expect(told?.sessions(in: work.id.inCatalog).map(\.id) == [tab.id.session, id.session])
        #expect(made.holders(of: id.session).count == 1)
        #expect(store.failedChanges == nil)

        await made.end()
    }

    /// Leaving right after a tap gives up what was asked. Once the machine's list
    /// is known again, either the machine made it, and nothing is said, or it did
    /// not, and the notice says so: never a notice for what was done, and never
    /// silence for what was not.
    @Test func leavingRightAfterATapSaysOnlyWhatWasNotDone() async throws {
        try await made.connect()

        let (work, tabs) = try await workspace(tabs: 2)
        let question = try #require(store.closingQuestion(for: tabs[0].id))

        store.rename(tabs[1].id, to: "left")
        store.close(question)
        store.enteredBackground()

        #expect(await made.eventually { !made.background.isHeld })
        #expect(store.failedChanges == nil)
        #expect(!machine.takesChanges)

        store.becameActive()

        #expect(await made.eventually { machine.standing == .connected && isSettled })

        let renamed = told?.session(tabs[1].id.session)?.name == "left"
        let closed = told?.session(tabs[0].id.session) == nil
        let notDone = (renamed ? [] : [FailedChange.What.rename]) + (closed ? [] : [.close])

        #expect(store.failedChanges?.changes.map(\.what) ?? [] == notDone)
        #expect(store.failedChanges?.changes.allSatisfy { $0.why == .noAnswer } ?? true)

        // The list shows what the machine has.
        #expect(tabs[1].label == (renamed ? "left" : tabs[1].label))
        #expect((store.tab(tabs[0].id) == nil) == closed)
        #expect(work.tabs.count == (closed ? 1 : 2))

        await made.end()
    }

    // MARK: Two at once

    /// Another Zutto names the same tab in the same moment: both end with the name
    /// the agent applied last, and neither is a failure.
    @Test func twoThatNameOneTabAtOnceEndTheSame() async throws {
        try await made.connect()

        let (_, tabs) = try await workspace(tabs: 1)
        let tab = tabs[0]
        let other = try await made.anotherZutto()

        other.channel.send(.rename(id: 1, session: tab.id.session, to: "theirs"))
        store.rename(tab.id, to: "mine")

        let reply = await answer(to: 1, in: other.lines)

        #expect(reply?.status == SessionExitStatus.done)
        #expect(await made.eventually { isSettled })

        let name = told?.session(tab.id.session)?.name

        #expect(name == "mine" || name == "theirs")
        #expect(await made.eventually { tab.label == told?.session(tab.id.session)?.name })
        #expect(tab.name == name)
        #expect(store.failedChanges == nil)

        other.channel.disconnect()
        await made.end()
    }
}
#endif
