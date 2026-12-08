//
//  CatalogRetrying.swift
//  Hangar
//

/// The one driver of everything the window tries again a while later: a machine's
/// agent the reducer tries again by itself (`CatalogEffect.retryLater`, then
/// `retryDue`), and a tab whose holder did not listen yet, or whose connection went
/// (`reattachDue`). The reducer decides what and when (`CatalogRetry`); this only
/// waits, on what `RetryTiming` says. A wake is `CatalogHandlers`'.
final class CatalogRetrying {
    var onAction: (CatalogAction) -> Void = { _ in }

    private let timing: any RetryTiming

    /// The wait under way for each machine, with the number that tells it from a
    /// later one.
    private var waiting: [CatalogMachine: (number: Int, task: Task<Void, Never>)] = [:]

    private var waits = 0

    /// The wait under way for each tab that attaches again.
    private var reattaching: [WorkspaceTab.ID: Task<Void, Never>] = [:]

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

    /// Attaches a tab again after the wait. A wait under way for it is given up.
    func reattachLater(_ tab: WorkspaceTab.ID, after wait: Duration) {
        reattaching[tab]?.cancel()
        reattaching[tab] = Task { [timing] in
            guard (try? await timing.sleep(for: wait)) != nil, !Task.isCancelled else {
                return
            }

            reattaching[tab] = nil
            onAction(.reattachDue(tab))
        }
    }

    /// How many tabs wait to attach again.
    var reattachingCount: Int {
        reattaching.count
    }
}
