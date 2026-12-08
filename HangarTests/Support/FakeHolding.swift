//
//  FakeHolding.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay

/// Holders for a keeper in the test's own process that start nothing: each start
/// says what `outcome` says, and what was asked is recorded.
@MainActor
final class FakeHolding: SessionHolding {
    /// What a start comes to.
    var outcome = SessionStarter.Outcome.started(4321)

    /// The sockets a holder was asked for, and the ones whose holder was ended, in
    /// order.
    private(set) var started: [String] = []
    private(set) var ended: [String] = []

    /// How many times it was asked to look.
    private(set) var looks = 0

    func start(socket: String) async -> SessionStarter.Outcome {
        started.append(socket)

        return outcome
    }

    func end(socket: String) {
        ended.append(socket)
    }

    func keep(_ keeper: CatalogKeeper) {
        looks += 1
    }

    func look() {
        looks += 1
    }
}
