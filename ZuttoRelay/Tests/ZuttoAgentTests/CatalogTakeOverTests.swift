//
//  CatalogTakeOverTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A daemon that finds the catalog's lock held, in the test's own process, against
/// an agent that holds it and misbehaves (`FakeKeeper`): it leaves the catalog, and
/// ends with 0, only when the one that holds it said it is as new or newer; a
/// `retire` that is never answered, a keeper with no socket, or one that cannot be
/// asked ends it with a status that is not 0; one that let the lock go without an
/// answer leaves it the catalog.
@Suite(.serialized)
@MainActor
struct CatalogTakeOverTests {
    private static let times = CatalogHandover.Times(
        connect: .milliseconds(300),
        answer: .milliseconds(500),
        retakes: 3,
        retakePause: .milliseconds(50),
        rounds: 2,
        roundPause: .milliseconds(50)
    )

    private static let older = AgentOrder(number: 1, installed: 1000)
    private static let newer = AgentOrder(number: 2, installed: 500)

    /// What this agent's daemon came to against the keeper.
    private static func takeOver(_ folder: TemporaryFolder, keeper: (CatalogPlace, String) throws -> FakeKeeper) async throws -> DaemonCatalog.Opening {
        let place = CatalogPlace(folder: folder.url.path + "/c")
        let socket = folder.url.path + "/a"
        let fake = try keeper(place, socket)

        defer {
            fake.close()
        }

        return await SessionDaemon.openTakingOver(
            place,
            socket: socket,
            hello: ServedCatalog.hello(catalog: ""),
            holding: FakeHolding(),
            order: Self.newer,
            times: Self.times,
            log: .none
        )
    }

    @Test func keeperThatIsAsNewOrNewerKeepsTheCatalog() async throws {
        let opening = try await Self.takeOver(try TemporaryFolder()) { place, socket in
            try FakeKeeper(place: place, socket: socket, order: AgentOrder(number: 2, installed: 900), retire: .neverAnswered)
        }

        #expect(opening.word == "held")
    }

    /// The time for the answer to `retire` runs out: not 0, to be started again.
    @Test func retireThatIsNeverAnsweredIsNotATakeOver() async throws {
        let opening = try await Self.takeOver(try TemporaryFolder()) { place, socket in
            try FakeKeeper(place: place, socket: socket, order: Self.older, retire: .neverAnswered)
        }

        #expect(opening.word == "not taken over")
    }

    /// No socket while the lock is held: nobody said it keeps the catalog.
    @Test func keeperWithoutASocketIsNotATakeOver() async throws {
        let opening = try await Self.takeOver(try TemporaryFolder()) { place, _ in
            try FakeKeeper(place: place, socket: nil, order: Self.older, retire: .neverAnswered)
        }

        #expect(opening.word == "not taken over")
    }

    /// The connection breaks after `retire`, and the lock is free: it is taken.
    @Test func keeperThatLetTheLockGoWithoutAnAnswerLeavesItTheCatalog() async throws {
        let opening = try await Self.takeOver(try TemporaryFolder()) { place, socket in
            try FakeKeeper(place: place, socket: socket, order: Self.older, retire: .letGoWithoutAnswer)
        }

        guard case .served(let catalog) = opening else {
            Issue.record("the catalog was not taken over: \(opening.word)")

            return
        }

        // Its lost sessions were lost under an agent that ran: not started again.
        #expect(catalog.wasTakenOver)

        catalog.close()
    }

    /// An agent before 0.1.4 speaks catalog version 1 alone: the pinned `hello` of
    /// the hand-over is what it answers, and it is asked to hand over.
    @Test func anAgentOfVersionOneIsAskedWithThePinnedHelloAndHandsOver() async throws {
        let folder = try TemporaryFolder()
        let place = CatalogPlace(folder: folder.url.path + "/c")
        let socket = folder.url.path + "/a"
        let keeper = try FakeKeeper(place: place, socket: socket, order: Self.older, retire: .letGoWithoutAnswer, speaks: .handover)

        defer {
            keeper.close()
        }

        let opening = await SessionDaemon.openTakingOver(
            place,
            socket: socket,
            hello: ServedCatalog.hello(catalog: ""),
            holding: FakeHolding(),
            order: Self.newer,
            times: Self.times,
            log: .none
        )

        guard case .served(let catalog) = opening else {
            Issue.record("the catalog was not taken over: \(opening.word)")

            return
        }

        #expect(keeper.hellos.first == .handoverHello)
        #expect(catalog.wasTakenOver)

        catalog.close()
    }

    /// A lock nobody holds is a start, not a take-over.
    @Test func catalogNobodyKeepsIsNotTakenOver() async throws {
        let folder = try TemporaryFolder()
        let opening = await SessionDaemon.openTakingOver(
            CatalogPlace(folder: folder.url.path + "/c"),
            socket: folder.url.path + "/a",
            hello: ServedCatalog.hello(catalog: ""),
            holding: FakeHolding(),
            order: Self.newer,
            times: Self.times,
            log: .none
        )

        guard case .served(let catalog) = opening else {
            Issue.record("the catalog was not served: \(opening.word)")

            return
        }

        #expect(!catalog.wasTakenOver)

        catalog.close()
    }
}

private extension DaemonCatalog.Opening {
    var word: String {
        switch self {
        case .served:
            "served"

        case .held:
            "held"

        case .notTakenOver:
            "not taken over"

        case .unavailable:
            "unavailable"
        }
    }
}
