//
//  ListedMachineReconnectTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A Mac's tabs while their Mac is not reached, and when it is again: they wait,
/// dimmed and taking no typing, and attach again under their kept ids once its agent
/// answers. A connection that ended without a word is never a loss there.
struct ListedMachineReconnectTests {
    private typealias M = ListedMachineSamples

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

        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))
        #expect(effects == [.tabs(.refuseTyping(tab)), .tabs(.reattachLater(tab))])
        #expect(state.focusedTab.flatMap(state.workspaceNote(for:)) == .reconnecting(machine: M.work.name))
    }

    /// Its agent still answers: the tab attaches again once its wait is over, under
    /// its kept id, what it had let go of first.
    @Test func aTabWaitingAttachesAgainWhileItsMacIsReached() throws {
        var (state, tab) = try Self.attached()
        let session = try #require(state.workspaces[id: tab.workspace]?.tabs[id: tab]?.relay?.session)

        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        let effects = workspacesReduce(state: &state, action: .reattachDue(tab))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(effects.contains(.tabs(.letGoOfSession(tab))))
        #expect(effects.contains(.tabs(.attachSession(tab, socket: state.catalogSocket(of: session, on: M.work), on: M.work))))
    }

    /// The Mac is not reached: its attached tabs wait, dimmed, also those whose own
    /// connection did not notice yet; a wait that is over attaches nothing then.
    @Test func aMacNotReachedHasItsTabsWaitUntilItsAgentAnswersAgain() throws {
        var (state, tab) = try Self.attached()

        let lost = workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .notReached("Network is unreachable"))))

        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))
        #expect(lost.contains(.tabs(.refuseTyping(tab))))
        #expect(lost.contains(.catalog(.retryLater(M.mac, after: .milliseconds(500)))))
        #expect(workspacesReduce(state: &state, action: .reattachDue(tab)) == [])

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

    /// The Mac restarted: the session ended, and the tab waits for the Mac's agent
    /// to start it again, which it does by itself at its start, or for the person:
    /// the window starts nothing.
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
        #expect(Self.phase(of: tab, in: state) == .unattached)
        #expect(!back.contains { if case .catalog(.send(M.mac, let request)) = $0 { request.ask == CatalogRequest.restartWord } else { false } })
    }

    /// Nothing comes over the machine's connection: its tab is dimmed and takes no typing at
    /// once, and its header says nothing. Something comes after all: the tab goes on as
    /// it was, is not attached anew, and takes typing again.
    @Test func aTabOfASuspectedMachineIsDimmedAndGoesOnWhenTheMachineWasThere() throws {
        var (state, tab) = try Self.attached()
        let before = state.workspaces
        let suspected = workspacesReduce(state: &state, action: .catalog(.suspected(M.mac)))

        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))
        #expect(suspected == [.tabs(.refuseTyping(tab))])
        #expect(state.workspaceNote(for: tab) == .reconnecting(machine: M.work.name))
        #expect(M.section(state)?.warning == nil)

        let back = workspacesReduce(state: &state, action: .catalog(.reached(M.mac, isSameConnection: true)))

        #expect(back == [.tabs(.takeTyping(tab))])
        #expect(state.workspaces == before)
        #expect(state.workspaceNote(for: tab) == nil)
    }

    /// Its own connection ended while the machine was suspected: it attaches anew.
    @Test func aTabThatLostItsConnectionMeanwhileAttachesAnewWhenTheMachineWasThere() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.suspected(M.mac)))
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        // Not over a connection that is suspected to be dead.
        #expect(workspacesReduce(state: &state, action: .reattachDue(tab)) == [])

        let back = workspacesReduce(state: &state, action: .catalog(.reached(M.mac, isSameConnection: true)))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(back.contains(.tabs(.letGoOfSession(tab))))
        #expect(back.contains { if case .tabs(.attachSession(tab, _, M.work)) = $0 { true } else { false } })
    }

    /// The machine was given up and its connection made anew: its tab attaches once the
    /// agent answers, or once it is known that the agent alone does not.
    @Test func aTabAttachesOverTheNewConnectionThoughTheAgentHangs() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.suspected(M.mac)))
        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .noReply)))
        workspacesReduce(state: &state, action: .catalog(.retryDue(M.mac)))

        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))

        let back = workspacesReduce(state: &state, action: .catalog(.reached(M.mac, isSameConnection: false)))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(back.contains { if case .tabs(.attachSession(tab, _, M.work)) = $0 { true } else { false } })
    }

    /// A tab of this Mac, and one that waits already, are none of a suspicion's.
    @Test func aSuspicionLeavesEveryOtherTabAlone() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.sessionEnded)), in: tab.workspace))

        let before = state.workspaces

        #expect(workspacesReduce(state: &state, action: .catalog(.suspected(M.mac))) == [])
        #expect(workspacesReduce(state: &state, action: .catalog(.reached(M.mac, isSameConnection: true))) == [])
        #expect(state.workspaces == before)
    }

    @Test func aTabWaitingStaysWaitingWhenItsOldConnectionEndsToo() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .notReached("Network is unreachable"))))

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        #expect(effects == [])
        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))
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

    /// An agent that stopped answering is not yet a Mac that is not reached: the tabs
    /// go on until the next try, through a connection checked anew, says so.
    @Test func anAgentThatStoppedAnsweringLeavesTheTabsAsTheyAre() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .noReply)))

        #expect(Self.phase(of: tab, in: state) == .attached)
    }

    /// While an agent that stopped answering is tried again, the Mac is not known to
    /// be reached: a tab whose own connection went keeps its last screen and waits.
    @Test func aTabWaitsWhileItIsNotKnownWhetherTheMacIsReached() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .noReply)))
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        #expect(workspacesReduce(state: &state, action: .reattachDue(tab)) == [])
        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))
    }

    /// A view that comes while the tab waits keeps it waiting: it takes no typing.
    @Test func aViewThatComesWhileTheTabWaitsKeepsItWaiting() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .notReached(""))))
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .attached(title: nil, status: nil)), in: tab.workspace))

        #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: true))
    }

    /// The Mac is reached, its agent not running: a tab whose own connection went
    /// attaches again all the same, as its holder answers.
    @Test func aTabAttachesAgainWhenTheMacIsReachedThoughItsAgentIsNot() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .agentNotRunning)))
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        let effects = workspacesReduce(state: &state, action: .reattachDue(tab))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(effects.contains { if case .tabs(.attachSession(tab, _, M.work)) = $0 { true } else { false } })
    }

    /// Dimmed while the Mac was not reached, the tabs attach again as soon as a try
    /// reaches it, though its agent is not running.
    @Test func dimmedTabsAttachAgainOnceTheMacIsReached() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .notReached(""))))
        workspacesReduce(state: &state, action: .catalog(.retryDue(M.mac)))

        let back = workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .agentNotRunning)))

        #expect(Self.phase(of: tab, in: state) == .rejoining)
        #expect(back.contains { if case .tabs(.attachSession(tab, _, M.work)) = $0 { true } else { false } })
    }

    /// The Mac is tried no more by itself: a dimmed tab says why, with Reconnect,
    /// which tries the Mac.
    @Test func aTabWaitingForAMacNotTriedAnyMoreOffersReconnect() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .catalog(.unreachable(M.mac, .notReached(""))))
        workspacesReduce(state: &state, action: .catalog(.retryDue(M.mac)))
        state.catalog.machines[M.mac]?.phase = .unreachable(.notReached("Host is down"))

        let note = WorkspaceNote.notTried(machine: M.work.name, .agentUnreachable(.notReached("Host is down")))

        // The tab's own last screen, dimmed under the note, not the whole area's note.
        #expect(state.areaNote == nil)
        #expect(state.shownPanes?.panes.map(\.content) == [.reconnecting(note)])
        #expect(note.offersReconnect)

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tab, .reconnect), in: tab.workspace))

        #expect(effects.contains(.catalog(.connect(M.mac))))
        #expect(state.catalog.machines[M.mac]?.phase == .connecting)
    }

    /// A tab that keeps failing to attach while its Mac is reached is lost after a
    /// limited number of tries.
    @Test func aTabThatKeepsFailingToAttachIsLostAfterItsTries() throws {
        var (state, tab) = try Self.attached()

        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.connectionLost)), in: tab.workspace))

        for _ in 0..<TabRelay.attachTriesAtMost {
            workspacesReduce(state: &state, action: .reattachDue(tab))
            workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.couldNotReach(.hostNotReached(reason: "x")))), in: tab.workspace))

            #expect(Self.phase(of: tab, in: state) == .reconnecting(hasView: false))
        }

        workspacesReduce(state: &state, action: .reattachDue(tab))
        workspacesReduce(state: &state, action: .tabs(.terminal(tab, .sessionLost(.couldNotReach(.hostNotReached(reason: "x")))), in: tab.workspace))

        #expect(Self.phase(of: tab, in: state) == .lost(.couldNotReach(.hostNotReached(reason: "x"))))
    }
}
