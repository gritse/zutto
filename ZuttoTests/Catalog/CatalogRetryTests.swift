//
//  CatalogRetryTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// When the window tries a Mac's agent again by itself: each trouble's way, the
/// waits, and what the reducer does with a Mac's end of a connection, a due try, a
/// wake and a connection that stayed. This Mac's agent is never tried here.
struct CatalogRetryTests {
    private static let work = CatalogMachine.machine("Work")
    private static let workspace = CatalogSamples.workspaceID
    private static let other = "8F3A1C02-77E4-4B19-9A2B-3C4D5E6F7083"

    /// The Mac's catalog, followed and ready, with a change on its way.
    private static func following() -> CatalogState {
        var known = MachineCatalog(phase: .ready, mirror: CatalogSamples.catalog(revision: 4))

        known.pending = [1: .create(id: 1, session: other, in: workspace)]
        known.asked = 2
        known.build = .tests

        return CatalogState(machines: [work: known])
    }

    @Test(arguments: [
        (CatalogTrouble.handingOver, CatalogRetry.afterHandOver),
        (.notReached("Connection timed out"), .growing),
        (.noReply, .growing),
        (.noAnswer, .growing),
        (.connectionEnded, .growing),
        (.agentNotRunning, .growing),
        (.notListening("No such file or directory"), .growing),
        (.linkFailed(status: 1, said: ""), .growing),
        (.notInstalled, .never),
        (.otherVersion, .never),
        (.olderVersion, .never),
        (.tooOld, .never),
        (.refused(status: 64, message: "no version in common"), .never),
        (.unreadable, .never),
    ])
    func eachTroubleOfAMacHasItsWay(trouble: CatalogTrouble, way: CatalogRetry) {
        #expect(CatalogRetry(after: trouble, on: Self.work) == way)
        #expect(CatalogRetry(after: trouble, on: .thisMac) == .never)
    }

    @Test func theWaitsGrowFromHalfASecondToTwoMinutes() {
        let waits = (0...9).map(CatalogRetry.wait(afterTries:))

        #expect(waits == [
            .milliseconds(500), .seconds(1), .seconds(2), .seconds(4), .seconds(8),
            .seconds(16), .seconds(32), .seconds(64), .seconds(120), .seconds(120),
        ])
    }

    @Test func onlyTheMacItselfNotReachedTakesItsTabsForLost() {
        #expect(CatalogTrouble.notReached("").saysTheMachineIsNotReached)
        #expect(!CatalogTrouble.noReply.saysTheMachineIsNotReached)
        #expect(!CatalogTrouble.noAnswer.saysTheMachineIsNotReached)
        #expect(!CatalogTrouble.agentNotRunning.saysTheMachineIsNotReached)
        #expect(!CatalogTrouble.handingOver.saysTheMachineIsNotReached)
        #expect(!CatalogTrouble.connectionEnded.saysTheMachineIsNotReached)

        #expect(CatalogTrouble.agentNotRunning.saysTheMachineIsReached)
        #expect(CatalogTrouble.handingOver.saysTheMachineIsReached)
        #expect(!CatalogTrouble.noReply.saysTheMachineIsReached)
        #expect(!CatalogTrouble.notReached("").saysTheMachineIsReached)
    }

    /// The network went: the Mac is tried again after a wait, what was asked stays to
    /// be asked again with its id, and its tabs are taken for lost.
    @Test func aMacNotReachedIsTriedAgainAfterAWaitKeepingWhatWasAsked() {
        var catalog = Self.following()

        expect(.unreachable(Self.work, .notReached("Network is unreachable")), on: &catalog, changes: CatalogChanges(
            effects: [.retryLater(Self.work, after: .milliseconds(500))],
            notReached: Self.work
        )) {
            $0.machines[Self.work]?.phase = .reconnecting(.notReached("Network is unreachable"))
            $0.machines[Self.work]?.retries = 1
        }
    }

    /// After about two minutes of tries what was asked is given up: the snapshot of
    /// the connection that comes settles what the window shows.
    @Test func whatWasAskedIsGivenUpAfterTwoMinutesOfTries() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.retries = 8

        expect(.unreachable(Self.work, .notReached("")), on: &catalog, changes: CatalogChanges(
            effects: [.retryLater(Self.work, after: .seconds(120))],
            changed: Self.work,
            refused: [Self.other],
            notReached: Self.work
        )) {
            $0.machines[Self.work]?.phase = .reconnecting(.notReached(""))
            $0.machines[Self.work]?.retries = 9
            $0.machines[Self.work]?.pending = [:]
        }
    }

    /// An agent that stopped answering is tried again, and says nothing of the Mac:
    /// its tabs neither wait nor attach again for it.
    @Test func anAgentThatStoppedAnsweringIsTriedAgainSayingNothingOfTheMac() {
        var catalog = Self.following()

        expect(.unreachable(Self.work, .noReply), on: &catalog, changes: CatalogChanges(
            effects: [.retryLater(Self.work, after: .milliseconds(500))]
        )) {
            $0.machines[Self.work]?.phase = .reconnecting(.noReply)
            $0.machines[Self.work]?.retries = 1
        }
    }

    @Test func eachTryInARowWaitsLonger() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.phase = .connecting
        catalog.machines[Self.work]?.retries = 3

        expect(.unreachable(Self.work, .agentNotRunning), on: &catalog, changes: CatalogChanges(
            effects: [.retryLater(Self.work, after: .seconds(4))],
            reached: Self.work
        )) {
            $0.machines[Self.work]?.phase = .reconnecting(.agentNotRunning)
            $0.machines[Self.work]?.retries = 4
        }
    }

    /// An update on the Mac: the next agent is connected to a moment later, also
    /// when `connect` met the hand-over before `hello`.
    @Test func aHandOverIsFollowedAMomentLater() {
        var catalog = Self.following()

        expect(.unreachable(Self.work, .handingOver), on: &catalog, changes: CatalogChanges(
            effects: [.retryLater(Self.work, after: .seconds(1))],
            reached: Self.work
        )) {
            $0.machines[Self.work]?.phase = .reconnecting(.handingOver)
            $0.machines[Self.work]?.handOvers = 1
        }
    }

    /// An agent that keeps handing over without a connection that stays between is
    /// said, and the person asks for the next try.
    @Test func handOversBeyondTheirNumberAreSaid() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.handOvers = CatalogRetry.handOversAtMost

        expect(.unreachable(Self.work, .handingOver), on: &catalog, changes: CatalogChanges(changed: Self.work, refused: [Self.other], reached: Self.work)) {
            $0.machines[Self.work]?.phase = .unreachable(.handingOver)
            $0.machines[Self.work]?.pending = [:]
        }
    }

    @Test func aMacWithoutZuttoIsNeverTriedByItself() {
        var catalog = Self.following()

        expect(.unreachable(Self.work, .notInstalled), on: &catalog, changes: CatalogChanges(changed: Self.work, refused: [Self.other], reached: Self.work)) {
            $0.machines[Self.work]?.phase = .unreachable(.notInstalled)
            $0.machines[Self.work]?.pending = [:]
        }
    }

    @Test func aDueTryConnects() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.phase = .reconnecting(.noReply)
        catalog.machines[Self.work]?.retries = 4

        // It stays `reconnecting` through the try, as the person sees it.
        expect(.retryDue(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)]))
    }

    /// A wait that the person's Reconnect or a wake made late tries nothing.
    @Test func aDueTryOfAMacNotWaitedForDoesNothing() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.phase = .unreachable(.notInstalled)

        expect(.retryDue(Self.work), on: &catalog)
    }

    @Test func aWakeTriesAtOnceAndTheWaitsGrowAgainFromTheFirst() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.phase = .reconnecting(.notReached("Network is unreachable"))
        catalog.machines[Self.work]?.retries = 7

        expect(.woke(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)])) {
            $0.machines[Self.work]?.retries = 0
        }
    }

    /// A wake while a try is under way counts the waits anew for the next one.
    @Test func aWakeWhileConnectingCountsTheWaitsAnew() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.phase = .connecting
        catalog.machines[Self.work]?.retries = 6

        expect(.woke(Self.work), on: &catalog) {
            $0.machines[Self.work]?.retries = 0
        }
    }

    @Test func aWakeLeavesAMacThatAnswersAsItIs() {
        var catalog = Self.following()

        expect(.woke(Self.work), on: &catalog)
    }

    @Test func reconnectByThePersonTriesAMacWaitedForAtOnce() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.phase = .reconnecting(.noReply)
        catalog.machines[Self.work]?.retries = 5
        catalog.machines[Self.work]?.handOvers = 2

        expect(.retry(Self.work), on: &catalog, changes: CatalogChanges(effects: [.connect(Self.work)], retried: true)) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.retries = 0
            $0.machines[Self.work]?.handOvers = 0
        }
    }

    /// Its program may have been updated: the next connection finds out. One that is being
    /// made already is left alone.
    @Test func reconnectByThePersonMakesAGoodConnectionAnew() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.awaitsSnapshot = true

        expect(.retry(Self.work), on: &catalog, changes: CatalogChanges(effects: [.disconnect(Self.work), .connect(Self.work)], retried: true)) {
            $0.machines[Self.work]?.phase = .connecting
            $0.machines[Self.work]?.subscription = nil
            $0.machines[Self.work]?.awaitsSnapshot = false
        }

        expect(.retry(Self.work), on: &catalog)
    }

    @Test func aConnectionThatStayedCountsTheTriesAnew() {
        var catalog = Self.following()

        catalog.machines[Self.work]?.retries = 5
        catalog.machines[Self.work]?.handOvers = 2

        expect(.stayedConnected(Self.work), on: &catalog) {
            $0.machines[Self.work]?.retries = 0
            $0.machines[Self.work]?.handOvers = 0
        }
    }

    /// After a reconnection what the agent replays is no news: no sound.
    @Test func whatIsReplayedAfterAReconnectionIsToldQuietly() {
        var catalog = Self.following()
        let running = [CatalogProgramStatus(id: "claude", state: "working", app: "claude")]

        catalog.machines[Self.work]?.subscription = 3
        catalog.machines[Self.work]?.phase = .connecting

        let changes = catalogReduce(catalog: &catalog, action: .told(Self.work, .status([CatalogSamples.sessionID: running])))

        #expect(changes.reported == Self.work)
        #expect(changes.reportedQuietly)
    }
}
