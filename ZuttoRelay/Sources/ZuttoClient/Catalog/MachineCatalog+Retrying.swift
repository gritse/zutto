//
//  MachineCatalog+Retrying.swift
//  Zutto
//

nonisolated extension MachineCatalog {
    /// Counts the next try of an agent that was not reached for this reason, and
    /// returns the wait before it, with whether what was asked and not answered is
    /// given up at it, or `nil` when it is not tried again by itself (`CatalogRetry`).
    ///
    /// A connection that was given up for its silence, with its tabs waiting for it, is
    /// followed by a try at once, which says whether the machine is there. It counts
    /// as every other: a machine that is silent again and again is asked no less for
    /// that, as each of its silences takes its time to be found out.
    ///
    /// - Parameter longest: The longest wait of the app (`CatalogState.longestWait`).
    mutating func planRetry(
        after trouble: CatalogTrouble,
        on machine: CatalogMachine,
        longest: Duration
    ) -> (wait: Duration, givesUpWhatWasAsked: Bool)? {
        switch CatalogRetry(after: trouble, on: machine) {
        case .never:
            return nil

        case .afterHandOver:
            guard handOvers < CatalogRetry.handOversAtMost else {
                return nil
            }

            handOvers += 1

            return (CatalogRetry.handOverWait, false)

        case .growing:
            let wait = CatalogRetry.wait(afterTries: retries, longest: longest)
            let givesUp = CatalogRetry.givesUpWhatWasAsked(afterTries: retries, longest: longest)

            if way == .suspected, trouble == .noReply {
                retries += 1

                return (.zero, givesUp)
            }

            if quickTries > 0, wait > CatalogRetry.longestAfterWake {
                quickTries -= 1

                return (CatalogRetry.longestAfterWake, givesUp)
            }

            retries += 1

            return (wait, givesUp)
        }
    }

    /// The tries in a row count from the first again.
    mutating func forgetRetries() {
        retries = 0
        handOvers = 0
    }

    /// Whether the machine is known to be reached: its agent answers, or said why it
    /// does not through a connection that reached the machine. While a try is made after
    /// the person's Reconnect, and after an end that leaves it open (an agent that
    /// stopped answering), it is not known, and a tab that waits waits on, unless the
    /// connection itself was seen to be there. While that is suspected to be dead, the
    /// machine counts as not reached, though its agent's last word was a good one.
    public var isMachineReached: Bool {
        if let way {
            return way == .open
        }

        return switch phase {
        case .ready: true
        case .connecting: false
        case .reconnecting(let trouble), .unreachable(let trouble): trouble.saysTheMachineIsReached
        }
    }
}
