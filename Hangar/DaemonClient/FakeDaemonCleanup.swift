//
//  FakeDaemonCleanup.swift
//  Hangar
//

import HangarRelay

/// Stands in for the clean-up of old copies, in tests, in previews and in the app
/// while it hosts the unit tests: it takes nothing away, and records what it was asked.
final class FakeDaemonCleanup: DaemonCleaning {
    enum Call: Equatable {
        case start(keepsLoginJob: Bool)
        case leftovers(besides: Set<String>)
        case endEverything(leftovers: [HolderProcess])
    }

    /// What `leftovers` finds.
    var found: [HolderProcess] = []

    private(set) var calls: [Call] = []

    func start(keepsLoginJob: Bool) {
        calls.append(.start(keepsLoginJob: keepsLoginJob))
    }

    func leftovers(besides sockets: Set<String>) -> [HolderProcess] {
        calls.append(.leftovers(besides: sockets))

        return found
    }

    func endEverything(leftovers: [HolderProcess]) async {
        calls.append(.endEverything(leftovers: leftovers))
    }
}
