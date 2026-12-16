//
//  AgentStartTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay

/// What `zutto-session connect` does on Linux, as a table: whether it starts the agent
/// first, and what it does after the daemon said what it said, or nothing.
struct AgentStartTests {
    @Test func agentIsStartedOnlyWhenNobodyHoldsTheLock() {
        #expect(AgentStart.step(lockIsHeld: false) == .startTheAgent)
        #expect(AgentStart.step(lockIsHeld: true) == .reach)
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
