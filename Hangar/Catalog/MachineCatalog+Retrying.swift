//
//  MachineCatalog+Retrying.swift
//  Hangar
//

nonisolated extension MachineCatalog {
    /// Counts the next try of an agent that was not reached for this reason, and
    /// returns the wait before it, or `nil` when it is not tried again by itself
    /// (`CatalogRetry`).
    mutating func planRetry(after trouble: CatalogTrouble, on machine: CatalogMachine) -> Duration? {
        switch CatalogRetry(after: trouble, on: machine) {
        case .never:
            return nil

        case .afterHandOver:
            guard handOvers < CatalogRetry.handOversAtMost else {
                return nil
            }

            handOvers += 1

            return CatalogRetry.handOverWait

        case .growing:
            let wait = CatalogRetry.wait(afterTries: retries)

            retries += 1

            return wait
        }
    }

    /// The tries in a row count from the first again.
    mutating func forgetRetries() {
        retries = 0
        handOvers = 0
    }

    /// Whether the Mac is known to be reached: its agent answers, or said why it
    /// does not through a connection that reached the Mac. While a first try is made,
    /// it is not known.
    var isMacReached: Bool {
        switch phase {
        case .ready: true
        case .connecting: false
        case .reconnecting(let trouble), .unreachable(let trouble): !trouble.saysTheMacIsNotReached
        }
    }
}
