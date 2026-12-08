//
//  FakeDaemonCleanup.swift
//  Hangar
//

/// Stands in for the clean-up of old copies, in tests, in previews and in the app
/// while it hosts the unit tests: it takes nothing away, and records what it was asked.
final class FakeDaemonCleanup: DaemonCleaning {
    enum Call: Equatable {
        case start(keepsLoginJob: Bool)
    }

    private(set) var calls: [Call] = []

    func start(keepsLoginJob: Bool) {
        calls.append(.start(keepsLoginJob: keepsLoginJob))
    }
}
