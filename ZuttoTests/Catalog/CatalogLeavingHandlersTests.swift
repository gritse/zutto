//
//  CatalogLeavingHandlersTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An app that is left and comes back, with the reducer, the handlers and the driver
/// of the retries together, as a store has them, against fake agents and a time that
/// moves when the test says. Four situations, not every phase: a connected machine,
/// one that waits for its next try, one being connected to, also when the return
/// follows at once, and one whose way waits for the person. The reducer alone, for
/// each phase, is in `CatalogLeavingTests`.
@MainActor
struct CatalogLeavingHandlersTests {
    private static let work = CatalogMachine.machine("Work")

    /// What a store does with the catalogs' part: every action through the reducer,
    /// and every effect to the handlers. Each handler gets a channel of its own, as
    /// an app makes one whenever the handlers ask.
    @MainActor
    private final class Following {
        var catalog = CatalogState()
        let timing = FakeRetryTiming()
        let handlers: CatalogHandlers

        /// Makes the channel of the next handler.
        private let making: (Int) -> FakeAgentChannel

        /// The channel of each handler that was made, in order.
        private(set) var channels: [FakeAgentChannel] = []

        /// Every action the handlers reported, in order.
        var reported: [CatalogAction] = []

        /// - Parameter making: Makes the channel of a handler, given how many were
        ///   made before it.
        init(_ making: @escaping (Int) -> FakeAgentChannel) {
            self.making = making
            handlers = CatalogHandlers(agent: nil, build: .tests, timing: timing)
            handlers.onAction = { [unowned self] action in
                reported.append(action)
                send(action)
            }
        }

        func send(_ action: CatalogAction) {
            execute(catalogReduce(catalog: &catalog, action: action).effects)
        }

        func begin() {
            execute(beginCatalog(of: CatalogLeavingHandlersTests.work, in: &catalog))
        }

        private func execute(_ effects: [CatalogEffect]) {
            for effect in effects {
                handlers.execute(effect) { channel() }
            }
        }

        private func channel() -> FakeAgentChannel {
            let channel = making(channels.count)

            channels.append(channel)

            return channel
        }

        var phase: CatalogPhase? {
            catalog.machines[CatalogLeavingHandlersTests.work]?.phase
        }

        /// How often any channel was asked for a connection.
        var connects: Int {
            channels.reduce(0) { $0 + $1.connects }
        }

        /// How many connections were reported as made, and how many troubles.
        var connected: Int {
            reported.count { if case .connected = $0 { true } else { false } }
        }

        var troubles: [CatalogTrouble] {
            reported.compactMap { if case .unreachable(_, let trouble) = $0 { trouble } else { nil } }
        }

        /// Lets what is under way come to its end, for a test that says nothing came.
        func settle() async {
            for _ in 0..<20 {
                await Task.yield()
            }

            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// Channels to one agent that keeps a catalog, a new one for each handler.
    private static func agent(revision: Int = 3) -> (Int) -> FakeAgentChannel {
        let first = FakeAgentChannel(catalog: CatalogSamples.catalog(revision: revision))

        return { made in
            made == 0 ? first : first.joined()
        }
    }

    /// A connected machine is disconnected at leaving and stays so, and the return
    /// connects it through a new channel and subscribes from the revision the app has.
    @Test func aConnectedMachineIsDisconnectedAtLeavingAndFollowedAgainOnTheReturn() async throws {
        let run = Following(Self.agent())

        run.begin()
        await waitUntil(timeout: .seconds(30)) { run.phase == .ready }

        let first = try #require(run.channels.first)

        #expect(first.sent == [.subscribe(id: 1, since: 0)])

        run.send(.left(Self.work))

        #expect(!first.isConnected)
        #expect(!run.handlers.isKept("Work"))
        #expect(run.phase == .connecting)
        #expect(run.catalog.machines[Self.work]?.mirror == CatalogSamples.catalog(revision: 3))

        let reported = run.reported.count

        run.timing.elapse(.seconds(3600))
        run.timing.wake()
        await run.settle()

        #expect(run.reported.count == reported)
        #expect(run.channels.count == 1)
        #expect(run.connects == 1)
        #expect(run.timing.waiting == 0)

        run.send(.returned(Self.work))
        await waitUntil(timeout: .seconds(30)) { run.phase == .ready }

        let second = try #require(run.channels.last)

        #expect(run.channels.count == 2)
        #expect(run.connects == 2)
        #expect(first.sent == [.subscribe(id: 1, since: 0)])
        #expect(second.sent == [.subscribe(id: 2, since: 3, catalog: CatalogSamples.catalogID)])
        #expect(run.troubles == [])

        run.send(.left(Self.work))
    }

    /// A machine that waits for its next try: the wait is dropped at leaving, so
    /// that no try comes due while the app is away, however long, and a wake tries
    /// nothing. The return tries at once.
    @Test func aWaitForTheNextTryIsDroppedAtLeavingAndNothingIsTriedWhileAway() async {
        let run = Following { _ in
            FakeAgentChannel(connections: [.notReached("Network is unreachable")])
        }

        run.begin()
        await waitUntil(timeout: .seconds(30)) { run.handlers.retrying.isWaiting(for: Self.work) }

        #expect(run.phase == .reconnecting(.notReached("Network is unreachable")))
        #expect(run.connects == 1)

        run.send(.left(Self.work))

        #expect(!run.handlers.retrying.isWaiting(for: Self.work))
        #expect(run.phase == .connecting)

        let reported = run.reported.count

        run.timing.elapse(.seconds(3600))
        run.timing.wake()
        await run.settle()

        #expect(run.reported.count == reported)
        #expect(run.connects == 1)

        run.send(.returned(Self.work))
        await waitUntil(timeout: .seconds(30)) { run.connects == 2 }

        #expect(run.channels.count == 2)
        #expect(run.connects == 2)

        run.send(.left(Self.work))
    }

    /// The app is left while the first connection is being made: what is made
    /// afterwards goes unsaid, and the return makes another.
    @Test func aConnectionBeingMadeAtLeavingIsLetGoUnsaid() async throws {
        let making = Self.agent()
        let run = Following { made in
            let channel = making(made)

            channel.waitsToConnect = made == 0

            return channel
        }

        run.begin()

        let first = try #require(run.channels.first)

        await waitUntil(timeout: .seconds(30)) { first.connects == 1 }

        run.send(.left(Self.work))
        first.letConnect()
        await run.settle()

        #expect(run.reported == [])
        #expect(!first.isConnected)
        #expect(run.phase == .connecting)

        run.send(.returned(Self.work))
        await waitUntil(timeout: .seconds(30)) { run.phase == .ready }

        #expect(run.channels.count == 2)
        #expect(run.connects == 2)
        #expect(run.channels.last?.isConnected == true)

        run.send(.left(Self.work))
    }

    /// The return follows the leaving at once, while the try that was let go is still
    /// under way: a `disconnect` and a `connect` in a row. The new handler connects
    /// through its own channel, and the old try, whatever it comes to afterwards, is
    /// said by nobody: one connection is reported, and no trouble.
    @Test(arguments: [false, true])
    func aReturnRightAfterLeavingConnectsOnceWhateverTheOldTryComesTo(oldTryFails: Bool) async throws {
        let making = Self.agent()
        let run = Following { made in
            let channel = making(made)

            if made == 0 {
                channel.waitsToConnect = true
                channel.connections = oldTryFails ? [.notReached("Network is unreachable")] : [nil]
            }

            return channel
        }

        run.begin()

        let old = try #require(run.channels.first)

        await waitUntil(timeout: .seconds(30)) { old.connects == 1 }

        run.send(.left(Self.work))
        run.send(.returned(Self.work))

        #expect(run.channels.count == 2)

        await waitUntil(timeout: .seconds(30)) { run.phase == .ready }

        // Only now does the old try end.
        old.letConnect()
        await run.settle()

        let new = try #require(run.channels.last)

        #expect(run.connected == 1)
        #expect(run.troubles == [])
        #expect(run.phase == .ready)
        #expect(run.connects == 2)
        #expect(!old.isConnected)
        #expect(old.sent == [])
        #expect(new.isConnected)
        #expect(new.sent == [.subscribe(id: 1, since: 0)])
        #expect(!run.handlers.retrying.isWaiting(for: Self.work))

        run.send(.left(Self.work))
    }

    /// A machine whose way waits for the person: leaving ends its connection's
    /// handler, and the return asks nothing of it. Only the person's try does.
    @Test func aMachineThatWaitsForThePersonIsNotAskedAtTheReturn() async {
        let trouble = CatalogTrouble.needsThePerson("the host key is not confirmed")
        let run = Following { _ in
            FakeAgentChannel(connections: [trouble])
        }

        run.begin()
        await waitUntil(timeout: .seconds(30)) { run.phase == .unreachable(trouble) }

        #expect(run.connects == 1)

        run.send(.left(Self.work))

        #expect(!run.handlers.isKept("Work"))
        #expect(run.phase == .unreachable(trouble))

        run.send(.returned(Self.work))
        run.timing.elapse(.seconds(3600))
        run.timing.wake()
        await run.settle()

        #expect(run.phase == .unreachable(trouble))
        #expect(run.channels.count == 1)
        #expect(run.connects == 1)
        #expect(run.troubles == [trouble])

        run.send(.retry(Self.work))
        await waitUntil(timeout: .seconds(30)) { run.connects == 2 }

        #expect(run.channels.count == 2)

        await waitUntil(timeout: .seconds(30)) { run.phase == .unreachable(trouble) }

        #expect(run.troubles == [trouble, trouble])

        run.send(.left(Self.work))
    }
}
