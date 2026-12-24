//
//  CatalogLeavingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// An app that is left and comes back, as the reducer has it: `left` lets a machine's
/// agent go, whatever was under way, and `returned` connects again only what `left`
/// let go, which a machine that waits for the person is not. Each test checks the
/// whole state and every effect. What the handlers make of the effects is in
/// `CatalogLeavingHandlersTests`. The Mac's app sends neither.
struct CatalogLeavingTests {
    private static let work = CatalogMachine.machine("Work")
    private static let home = CatalogMachine.machine("Home")
    private static let seed = UUID(uuidString: "11111111-2222-4333-8444-555555555555") ?? UUID()
    private static let workspace = CatalogSamples.workspaceID
    private static let session = CatalogSamples.sessionID
    private static let other = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"

    /// A machine's catalog that was followed, with what the agent told beside it, in
    /// this phase.
    private static func followed(_ phase: CatalogPhase) -> MachineCatalog {
        var known = MachineCatalog(phase: phase, mirror: CatalogSamples.catalog(revision: 4))
        var facts = CatalogFacts()

        facts.directory = "/Users/me/work"

        known.titles = [session: "claude at work"]
        known.facts = [session: facts]
        known.asked = 2
        known.seed = seed
        known.build = .tests
        known.greeting = AgentGreeting()

        return known
    }

    /// The catalogs of two machines, the first in this state.
    private static func catalogs(work known: MachineCatalog) -> CatalogState {
        CatalogState(machines: [work: known, home: followed(.ready)])
    }

    /// What `left` makes of a machine, whatever it was: the changes named here, and
    /// then the return, which connects and takes the flag back.
    private func expectLeftAndReturnedTo(_ catalog: inout CatalogState, sourceLocation: SourceLocation = #_sourceLocation, left: (inout MachineCatalog) -> Void = { _ in }) {
        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work)]), sourceLocation: sourceLocation) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.isLeft = true

            if var known = $0.machines[Self.work] {
                left(&known)
                $0.machines[Self.work] = known
            }
        }

        expect(.returned(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)]), sourceLocation: sourceLocation) {
            $0.machines[Self.work]?.isLeft = false
        }
    }

    // MARK: Each phase, left and returned to

    /// Nothing is known of the machine yet: the try under way is let go, and the
    /// return makes another.
    @Test func aMachineBeingConnectedToForTheFirstTimeIsLetGoAndConnectedToAnew() {
        var catalog = Self.catalogs(work: MachineCatalog())

        expectLeftAndReturnedTo(&catalog)

        #expect(catalog.machines[Self.work] == MachineCatalog())
    }

    /// The agent answered `hello` and not yet `subscribe`: the subscription and the
    /// snapshot it awaited are forgotten, so that nothing of the old connection is
    /// waited for.
    @Test func aMachineWhoseSubscribeIsNotAnsweredForgetsItsSubscription() {
        var known = MachineCatalog(subscription: 1, awaitsSnapshot: true)

        known.asked = 1
        known.seed = Self.seed
        known.build = .tests
        known.greeting = AgentGreeting()

        var catalog = Self.catalogs(work: known)

        expectLeftAndReturnedTo(&catalog) {
            $0.subscription = nil
            $0.awaitsSnapshot = false
        }
    }

    /// The same after a hand-over, with a mirror that is shown: it stays.
    @Test func aMachineSubscribingAgainForgetsItsSubscriptionAndKeepsItsMirror() {
        var known = Self.followed(.ready)

        known.subscription = 3
        known.asked = 3

        var catalog = Self.catalogs(work: known)

        expectLeftAndReturnedTo(&catalog) {
            $0.subscription = nil
        }

        #expect(catalog.machines[Self.work]?.mirror == CatalogSamples.catalog(revision: 4))
    }

    /// The mirror, the titles and what runs in the sessions stay as they were shown,
    /// and the other machine is not touched.
    @Test func aReadyMachineIsConnectingAgainAndKeepsWhatItShowed() {
        var catalog = Self.catalogs(work: Self.followed(.ready))

        expectLeftAndReturnedTo(&catalog)

        #expect(catalog.machines[Self.work] == Self.followed(.connecting))
        #expect(catalog.machines[Self.home] == Self.followed(.ready))
    }

    /// A machine that waits to be tried again: the tries count from the first, and
    /// the return tries at once.
    @Test func aMachineWaitingForItsNextTryCountsItsTriesAnew() {
        var known = Self.followed(.reconnecting(.notReached("Network is unreachable")))

        known.retries = 6
        known.handOvers = 2

        var catalog = Self.catalogs(work: known)

        expectLeftAndReturnedTo(&catalog) {
            $0.retries = 0
            $0.handOvers = 0
        }
    }

    /// A machine that is not tried again by itself because of the program there is
    /// tried once on the return: it may have been installed or updated meanwhile.
    @Test(arguments: [
        CatalogTrouble.notInstalled, .tooOld, .olderVersion, .refused(status: 64, message: "no version in common"),
    ])
    func aMachineThatIsNotTriedByItselfIsTriedOnceOnTheReturn(trouble: CatalogTrouble) {
        var catalog = Self.catalogs(work: Self.followed(.unreachable(trouble)))

        expectLeftAndReturnedTo(&catalog)
    }

    /// A machine whose way waits for the person is not: leaving the app mended
    /// nothing, and the return is no try of the person's. Its connection is ended as
    /// any, and the machine stays as it is, not left, however often the app goes and
    /// comes. The person's try connects it as ever.
    @Test func aMachineThatWaitsForThePersonIsLeftAsItIsAndNotTriedOnTheReturn() {
        let trouble = CatalogTrouble.needsThePerson("the host key is not confirmed")
        var catalog = Self.catalogs(work: Self.followed(.unreachable(trouble)))

        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work)]))
        expect(.returned(Self.work), on: &catalog)
        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work)]))
        expect(.woke(Self.work), on: &catalog)
        expect(.returned(Self.work), on: &catalog)

        #expect(catalog.machines[Self.work] == Self.followed(.unreachable(trouble)))

        expect(.retry(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)], retried: true)) {
            $0.machines[Self.work]?.phase = .connecting
        }
    }

    // MARK: Sent twice, and without the other

    @Test func aSecondLeftChangesNothing() {
        var catalog = Self.catalogs(work: Self.followed(.ready))

        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work)])) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.isLeft = true
        }

        expect(.left(Self.work), on: &catalog)
    }

    @Test func aSecondReturnedChangesNothing() {
        var catalog = Self.catalogs(work: Self.followed(.ready))

        expectLeftAndReturnedTo(&catalog)

        expect(.returned(Self.work), on: &catalog)
    }

    /// Becoming active is no return: a machine that was not left is as it was, also
    /// one that waits for the person, or for its next try.
    @Test(arguments: [
        CatalogPhase.connecting, .ready, .reconnecting(.noReply), .unreachable(.notInstalled),
        .unreachable(.needsThePerson("the host key is not confirmed")),
    ])
    func returnedWithoutLeftChangesNothing(phase: CatalogPhase) {
        var catalog = Self.catalogs(work: Self.followed(phase))

        expect(.returned(Self.work), on: &catalog)
    }

    @Test func aMachineThatIsNotFollowedIsNeitherLeftNorReturnedTo() {
        var catalog = CatalogState(machines: [Self.home: Self.followed(.ready)])

        expect(.left(Self.work), on: &catalog)
        expect(.returned(Self.work), on: &catalog)
    }

    // MARK: What was asked

    /// What was asked and not answered is given up at leaving, as for a machine that
    /// is not tried again by itself: the start among it is refused, the import is
    /// told that no list comes, and the return asks nothing again.
    @Test func whatWasAskedAndNotAnsweredIsGivenUpAtLeaving() {
        var known = Self.followed(.ready)
        let create = CatalogRequest.create(id: 3, session: Self.other, in: Self.workspace)
        let close = CatalogRequest.close(id: 4, workspace: Self.workspace)

        known.pending = [3: create, 4: close]
        known.claudeListing = 5
        known.asked = 5

        var catalog = Self.catalogs(work: known)

        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(
            effects: [.disconnect(Self.work)],
            changed: Self.work,
            refused: [Self.other],
            claudeSessions: .notReached
        )) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.pending = [:]
            $0.machines[Self.work]?.claudeListing = nil
            $0.machines[Self.work]?.isLeft = true
        }

        expect(.returned(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)])) {
            $0.machines[Self.work]?.isLeft = false
        }

        let subscribe = CatalogRequest.subscribe(id: 6, since: 4, catalog: CatalogSamples.catalogID)

        expect(.connected(Self.work, seed: UUID(), build: .tests), on: &catalog, changes: CatalogChanges(effects: [.send(Self.work, subscribe)])) {
            $0.machines[Self.work]?.asked = 6
            $0.machines[Self.work]?.subscription = 6
        }
    }

    // MARK: While away

    /// A wait that was under way at leaving is dropped with the connection. Should
    /// its end arrive all the same, it tries nothing.
    @Test func aRetryDueWhileAwayTriesNothing() {
        var known = Self.followed(.reconnecting(.notReached("Network is unreachable")))

        known.retries = 3

        var catalog = Self.catalogs(work: known)

        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work)])) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.retries = 0
            $0.machines[Self.work]?.isLeft = true
        }

        expect(.retryDue(Self.work), on: &catalog)
    }

    /// Every action the reducer takes but the return, sent to a machine that was
    /// ready when it was left, changes nothing and has no effect, so none of them
    /// connects, asks or waits. It says nothing of what an app writes into the state
    /// past the reducer (`MachineCatalog.ask`), which the flag does not hold back.
    @Test func noActionButTheReturnDoesAnythingToAMachineThatWasLeft() {
        var catalog = Self.catalogs(work: Self.followed(.ready))

        expect(.left(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work)])) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.isLeft = true
        }

        let late: [CatalogAction] = [
            .retry(Self.work),
            .retryDue(Self.work),
            .woke(Self.work),
            .stayedConnected(Self.work),
            .connected(Self.work, seed: UUID(), build: .tests),
            .told(Self.work, .snapshot(CatalogSamples.catalog(revision: 9))),
            .replied(Self.work, .done(id: 2, revision: 4)),
            .unreachable(Self.work, .notReached("Network is unreachable")),
            .unreachable(Self.work, .handingOver),
            .unreachable(Self.work, .notInstalled),
            .left(Self.work),
        ]

        for action in late {
            expect(action, on: &catalog)
        }

        // The other machine goes on meanwhile.
        expect(.unreachable(Self.home, .noReply), on: &catalog, changes: CatalogChanges(effects: [.retryLater(Self.home, after: .milliseconds(500))])) {
            $0.machines[Self.home]?.phase = .reconnecting(.noReply)
            $0.machines[Self.home]?.retries = 1
        }
    }

    // MARK: The return, to its end

    /// The return of a machine that was ready: it subscribes from the revision it
    /// has, and the answer makes it ready and reached again, which is what has a tab
    /// that waited attach.
    @Test func aMachineReturnedToSubscribesFromItsRevisionAndIsReachedAgain() {
        var catalog = Self.catalogs(work: Self.followed(.ready))

        expectLeftAndReturnedTo(&catalog)

        #expect(catalog.machines[Self.work]?.isMachineReached == false)

        let subscribe = CatalogRequest.subscribe(id: 3, since: 4, catalog: CatalogSamples.catalogID)

        expect(.connected(Self.work, seed: UUID(), build: .tests), on: &catalog, changes: CatalogChanges(effects: [.send(Self.work, subscribe)])) {
            $0.machines[Self.work]?.asked = 3
            $0.machines[Self.work]?.subscription = 3
        }

        expect(.replied(Self.work, .done(id: 3, revision: 4)), on: &catalog, changes: CatalogChanges(turnedReady: Self.work, reached: Self.work)) {
            $0.machines[Self.work]?.phase = .ready
            $0.machines[Self.work]?.subscription = nil
            $0.machines[Self.work]?.firstWorkspaceDue = true
        }
    }
}
