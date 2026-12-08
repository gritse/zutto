//
//  SessionFactsWatcher.swift
//  Hangar Agent
//

/// Looks at what runs in the catalog's sessions now and then, while anyone
/// subscribes, and not at all otherwise: with Hangar quit the agent wakes for
/// nothing of it. What a look finds is the keeper's (`CatalogKeeper+Facts.swift`).
@MainActor
final class SessionFactsWatcher {
    /// How long there is between two looks.
    nonisolated static let usualEvery = Duration.seconds(1)

    var every = usualEvery

    /// Looks once.
    var look: (@MainActor () -> Void)?

    /// How many looks there were, for a test.
    private(set) var lookCount = 0

    private var looking: Task<Void, Never>?

    var isWatching: Bool {
        looking != nil
    }

    /// Looks from now on, or no more.
    func watch(_ isOn: Bool) {
        looking?.cancel()
        looking = nil

        guard isOn else {
            return
        }

        looking = Task { [weak self] in
            while !Task.isCancelled, let self {
                lookCount += 1
                look?()

                try? await Task.sleep(for: every, tolerance: every / 4)
            }
        }
    }
}
