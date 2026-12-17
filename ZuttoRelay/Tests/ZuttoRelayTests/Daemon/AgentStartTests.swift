//
//  AgentStartTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay

/// What `zutto-session connect` does on Linux, as a table: whether it starts the agent
/// first, or a newer one that takes the catalog over, and what it does after the
/// daemon said what it said, or nothing.
struct AgentStartTests {
    @Test func agentIsStartedOnlyWhenNobodyHoldsTheLock() {
        #expect(AgentStart.step(lockIsHeld: false) == .startTheAgent)
        #expect(AgentStart.step(lockIsHeld: true) == .reach)
    }

    private static let own = AgentOrder(number: 6, installed: 2000)

    /// With the lock held, a newer agent is started only when the keeper said that it
    /// comes before this program: a lower number, or the same number installed
    /// earlier. One that comes after it or is the same, says no number, does not
    /// answer, or was not asked is reached as it is, as it is when this program's
    /// own order is not known.
    @Test(arguments: [
        (KeeperHello.Answer?.some(.order(AgentOrder(number: 5, installed: 9000))), Optional(own), AgentStart.Step.handOver),
        (.order(AgentOrder(number: 6, installed: 1000)), own, .handOver),
        (.order(own), own, .reach),
        (.order(AgentOrder(number: 6, installed: 3000)), own, .reach),
        (.order(AgentOrder(number: 7, installed: 0)), own, .reach),
        (.noNumber, own, .reach),
        (.noAnswer, own, .reach),
        (nil, own, .reach),
        (.order(AgentOrder(number: 5, installed: 0)), nil, .reach),
    ])
    func newerAgentIsStartedWhenTheKeeperComesBefore(keeper: KeeperHello.Answer?, own: AgentOrder?, step: AgentStart.Step) {
        #expect(AgentStart.step(lockIsHeld: true, keeper: keeper, own: own) == step)
        #expect(AgentStart.step(lockIsHeld: false, keeper: keeper, own: own) == .startTheAgent)
    }

    @Test(arguments: [
        (SessionStarter.Said.line("serving"), false, AgentStart.Then.reach),
        (.line("kept"), false, .reach),
        (.line("serving"), true, .reach),
        (.line("error: no catalog"), false, .fail("no catalog")),
        (.line("error: no catalog"), true, .reach),
        (.line("what"), false, .fail("what it said cannot be read")),
        (.nothing, false, .fail("it ended before it served its catalog; the system's log says why")),
        (.nothingInTime, false, .fail("it did not serve its catalog in time")),
        // Another `connect`'s daemon keeps it now: `AgentBridge` waits for it.
        (.nothing, true, .reach),
        (.nothingInTime, true, .reach),
    ])
    func whatComesAfterTheStart(said: SessionStarter.Said, lockIsHeld: Bool, then: AgentStart.Then) {
        #expect(AgentStart.then(after: said, lockIsHeld: lockIsHeld) == then)
    }
}
