//
//  FakeAgentWatcher.swift
//  Hangar
//

/// Stands in for what watches the daemon, in tests and in the app while it hosts the
/// unit tests: it looks at nothing, and records what it was asked.
final class FakeAgentWatcher: AgentWatching {
    enum Call: Equatable {
        case check
        case openSettings
    }

    private(set) var calls: [Call] = []

    var onStanding: (AgentStanding) -> Void = { _ in }

    /// What a check finds, if anything: it is said at once.
    var standing: AgentStanding?

    func check() {
        calls.append(.check)

        if let standing {
            onStanding(standing)
        }
    }

    func openSettings() {
        calls.append(.openSettings)
    }
}
