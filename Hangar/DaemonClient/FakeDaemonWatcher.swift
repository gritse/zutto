//
//  FakeDaemonWatcher.swift
//  Hangar
//

/// Stands in for what watches the daemon, in tests and in the app while it hosts the
/// unit tests: it looks at nothing, and records what it was asked.
final class FakeDaemonWatcher: DaemonWatching {
    enum Call: Equatable {
        case check
        case prepare
    }

    private(set) var calls: [Call] = []

    var onStanding: (DaemonStanding) -> Void = { _ in }

    /// What a check finds, if anything: it is said at once.
    var standing: DaemonStanding?

    func prepare() {
        calls.append(.prepare)

        if let standing {
            onStanding(standing)
        }
    }

    func check() {
        calls.append(.check)

        if let standing {
            onStanding(standing)
        }
    }
}
