//
//  RemoteMacReconnectTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A Mac's tabs while their Mac is not reached, and when it is again: they wait,
/// dimmed and taking no typing, and attach again under their kept ids once its agent
/// answers. A connection that ended without a word is never a loss there.
struct RemoteMacReconnectTests {
    private typealias M = RemoteMacSamples

    /// The Mac's workspace selected, its one tab attached and painted.
    private static func attached() throws -> (state: WorkspacesState, tab: WorkspaceTab.ID) {
        var state = M.both()
        let workspace = try #require(M.macWorkspace(state))
        let tab = try #require(workspace.selectedTab)

        workspacesReduce(state: &state, action: .selectWorkspace(workspace.id))
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .attached(title: nil, status: nil)), in: workspace.id))

        return (state, tab)
    }

    private static func phase(of tab: WorkspaceTab.ID, in state: WorkspacesState) -> TabRelayPhase? {
        state.workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.phase
    }

    @Test func aTabWhoseConnectionWentWaitsDimmedAndTakesNoTyping() throws {
        var (state, tab) = try Self.attached()

        #expect(Self.phase(of: tab, in: state) == .attached)

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        #expect(Self.phase(of: tab, in: state) == .reconnecting)
        #expect(effects == [.tabs(.refuseTyping(tab)), .tabs(.reattachLater(tab))])
        #expect(state.selectedWorkspaceNote == .reconnecting(machine: M.work.name))
    }

    /// Its agent still answers: the tab attaches again once its wait is over, under
    /// its kept id, what it had let go of first.
    @Test func aTabWaitingAttachesAgainWhileItsMacIsReached() throws {
        var (state, tab) = try Self.attached()
        let session = try #require(state.workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.session)

        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        let effects = workspacesReduce(state: &state, action: .catalog(.reattachDue(tab)))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(effects.contains(.tabs(.attachSession(tab, socket: state.catalogSocket(of: session, on: M.work), on: M.work))))
    }

    /// The Mac is not reached: its attached tabs wait, dimmed, also those whose own
    /// connection did not notice yet; a wait that is over attaches nothing then.
    @Test func aMacNotReachedHasItsTabsWaitUntilItsAgentAnswersAgain() throws {
        var (state, tab) = try Self.attached()

        let lost = workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .noReply)))

        #expect(Self.phase(of: tab, in: state) == .reconnecting)
        #expect(lost.contains(.tabs(.refuseTyping(tab))))
        #expect(lost.contains(.catalog(.retryLater(M.mac, after: .milliseconds(500)))))
        #expect(workspacesReduce(state: &state, action: .catalog(.reattachDue(tab))) == [])

        // The wait is over, the agent answers and subscribes again: the tab attaches.
        workspacesReduce(state: &state, action: .catalog(.retryDue(M.mac)))
        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests)))

        let subscription = try #require(state.catalog.machines[M.mac]?.subscription)
        let back = workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .done(id: subscription, revision: 3))))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(back.contains(.tabs(.letGoOfSession(tab))))
        #expect(back.contains { if case .tabs(.attachSession(tab, _, M.work)) = $0 { true } else { false } })
    }

    /// An agent that is not running is on a Mac that was reached: its tabs go on.
    @Test func anAgentNotRunningLeavesTheTabsAsTheyAre() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .agentNotRunning)))

        #expect(Self.phase(of: tab, in: state) == .attached)
    }

    /// The Mac restarted: the session ended, and the tab waits to be shown, which
    /// starts it again, as any tab whose session ended.
    @Test func aTabWhoseSessionEndedMeanwhileIsNotAttachedAgain() throws {
        var (state, tab) = try Self.attached()
        var ended = CatalogSamples.catalog(revision: 4)

        ended.sessions[0].state = .ended

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .notReached("Network is unreachable"))))
        workspacesReduce(state: &state, action: .catalog(.retryDue(M.mac)))
        workspacesReduce(state: &state, action: .catalog(.connected(M.mac, seed: M.seed, build: .tests)))
        workspacesReduce(state: &state, action: .catalog(.told(M.mac, .snapshot(ended))))

        let subscription = try #require(state.catalog.machines[M.mac]?.subscription)
        let back = workspacesReduce(state: &state, action: .catalog(.replied(M.mac, .done(id: subscription, revision: 4))))

        #expect(back.contains(.tabs(.letGoOfSession(tab))))
        #expect(!back.contains { if case .tabs(.attachSession(tab, _, _)) = $0 { true } else { false } })
        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(back.contains { if case .catalog(.send(M.mac, let request)) = $0 { request.ask == CatalogRequest.restartWord } else { false } })
    }

    @Test func aTabWaitingStaysWaitingWhenItsOldConnectionEndsToo() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .noReply)))

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        #expect(effects == [])
        #expect(Self.phase(of: tab, in: state) == .reconnecting)
    }

    /// The Mac's status while it is tried again by itself, and while a hand-over is
    /// followed, which is no news.
    @Test func aMacTriedAgainByItselfSaysSoAndAHandOverSaysNothing() throws {
        var (state, _) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .noReply)))

        #expect(state.status(of: M.work) == .reconnecting(.noReply))
        #expect(M.section(state)?.warning?.contains("tries again by itself") == true)

        workspacesReduce(state: &state, action: .catalog(.retryDue(M.mac)))
        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .handingOver)))

        #expect(state.status(of: M.work) == .connecting)
    }
}
