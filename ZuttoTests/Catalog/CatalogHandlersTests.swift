//
//  CatalogHandlersTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The handlers of all machines: which connection to a machine's agent they ask for
/// and when, and an app without an agent of its own beside it.
@MainActor
struct CatalogHandlersTests {
    private static let work = CatalogMachine.machine("Work")

    /// A machine's connection is asked for when the first effect needs its handler,
    /// and not again while that one is kept: not for a wait, and not to end it.
    @Test func aMachinesConnectionIsAskedForOnlyWhileItHasNoHandler() async {
        let handlers = CatalogHandlers(agent: FakeAgentChannel(), build: .tests, timing: FakeRetryTiming())
        let agent = FakeAgentChannel()
        var asked = 0
        let making = {
            asked += 1

            return agent as (any AgentConnecting)?
        }

        handlers.execute(.retryLater(Self.work, after: .seconds(8)), agent: making)

        #expect(asked == 0)
        #expect(!handlers.isKept("Work"))

        handlers.execute(.connect(Self.work), agent: making)
        await waitUntil(timeout: .seconds(30)) { agent.isConnected }
        handlers.execute(.send(Self.work, .ping(id: 1)), agent: making)

        #expect(asked == 1)
        #expect(handlers.isKept("Work"))

        handlers.execute(.disconnect(Self.work), agent: making)

        #expect(asked == 1)
        #expect(!handlers.isKept("Work"))

        handlers.execute(.connect(Self.work), agent: making)

        #expect(asked == 2)

        handlers.execute(.disconnect(Self.work), agent: making)
    }

    /// A machine the list does not have is connected to no more: no handler is made.
    @Test func aMachineWithoutAConnectionGetsNoHandler() {
        let handlers = CatalogHandlers(agent: FakeAgentChannel(), build: .tests, timing: FakeRetryTiming())

        handlers.execute(.connect(Self.work)) { nil }

        #expect(!handlers.isKept("Work"))
    }

    /// This Mac's agent is never asked for: it is the one the handlers were made with.
    @Test func thisMacsAgentIsTheOneHandedIn() async {
        let agent = FakeAgentChannel()
        let handlers = CatalogHandlers(agent: agent, build: .tests, timing: FakeRetryTiming())
        var asked = 0

        handlers.execute(.connect(.thisMac)) {
            asked += 1

            return nil
        }
        await waitUntil(timeout: .seconds(30)) { agent.isConnected }

        #expect(asked == 0)
        #expect(agent.isConnected)

        handlers.execute(.disconnect(.thisMac)) { nil }
    }

    /// An app without an agent beside it has no handler for this Mac: what is for this
    /// Mac's catalog is dropped, and the machines' handlers work as ever.
    @Test func handlersWithoutAnAgentOfThisMacDropWhatIsForIt() async {
        let handlers = CatalogHandlers(agent: nil, build: .tests, timing: FakeRetryTiming())
        let agent = FakeAgentChannel()
        var actions: [CatalogAction] = []

        handlers.onAction = { actions.append($0) }
        handlers.execute(.connect(.thisMac)) { nil }
        handlers.execute(.send(.thisMac, .ping(id: 1))) { nil }

        #expect(handlers.thisMac == nil)

        handlers.execute(.connect(Self.work)) { agent }
        await waitUntil(timeout: .seconds(30)) { !actions.isEmpty }

        #expect(actions.allSatisfy { $0.machine == Self.work })
        #expect(agent.isConnected)

        handlers.execute(.disconnect(Self.work)) { agent }
    }
}
