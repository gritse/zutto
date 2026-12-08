//
//  SessionLookups.swift
//  Hangar Agent
//

/// The looks for the program in each session that are on their way
/// (`CatalogKeeper+Tracking.swift`): one at a time for each session, a moment after
/// its program last reported, a newer report ending the one before. Cancelling a look
/// ends what it started (`ProgramOutput`).
@MainActor
final class SessionLookups {
    /// The look on its way for each session, and its number.
    private var lookups: [String: (number: Int, task: Task<Void, Never>)] = [:]

    private var count = 0

    /// Whether no look is on its way.
    var isIdle: Bool {
        lookups.isEmpty
    }

    /// Looks a moment from now, in place of a look on its way for the session.
    func look(for id: String, after delay: Duration, _ looking: @escaping @MainActor () async -> Void) {
        forget(id)
        count += 1

        let number = count

        let task = Task { [weak self] in
            try? await Task.sleep(for: delay)

            if !Task.isCancelled {
                await looking()
            }

            if self?.lookups[id]?.number == number {
                self?.lookups[id] = nil
            }
        }

        lookups[id] = (number, task)
    }

    /// Drops the look on its way for a session.
    func forget(_ id: String) {
        lookups.removeValue(forKey: id)?.task.cancel()
    }

    /// Drops every look.
    func cancelAll() {
        for id in lookups.keys {
            forget(id)
        }
    }
}
