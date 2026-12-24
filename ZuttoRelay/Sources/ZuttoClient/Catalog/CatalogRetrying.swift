//
//  CatalogRetrying.swift
//  Zutto
//

/// The one driver of the agents that are tried again a while later: a machine's agent
/// the reducer tries again by itself (`CatalogEffect.retryLater`, then `retryDue`).
/// The reducer decides what and when (`CatalogRetry`); this only waits, on what
/// `RetryTiming` says. A wake is `CatalogHandlers`'. A tab that attaches again waits
/// in the window's own driver (`TabReattaching`).
final class CatalogRetrying {
    var onAction: (CatalogAction) -> Void = { _ in }

    private let timing: any RetryTiming

    /// The wait under way for each machine, with the number that tells it from a
    /// later one.
    private var waiting: [CatalogMachine: (number: Int, task: Task<Void, Never>)] = [:]

    private var waits = 0

    init(timing: any RetryTiming) {
        self.timing = timing
    }

    /// Whether a machine's agent waits to be tried again.
    func isWaiting(for machine: CatalogMachine) -> Bool {
        waiting[machine] != nil
    }

    /// Tries a machine's agent again after the wait: says `retryDue` then. A wait
    /// under way for it is given up.
    func retry(_ machine: CatalogMachine, after wait: Duration) {
        cancel(machine)
        waits += 1

        let number = waits
        let task = Task { [timing] in
            do {
                try await timing.sleep(for: wait)
            } catch {
                return
            }

            guard waiting[machine]?.number == number else {
                return
            }

            waiting[machine] = nil
            onAction(.retryDue(machine))
        }

        waiting[machine] = (number, task)
    }

    /// Gives up the wait for a machine's agent, if one is under way.
    func cancel(_ machine: CatalogMachine) {
        waiting.removeValue(forKey: machine)?.task.cancel()
    }
}
