//
//  ChangesState.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// What the person asked of the machines' agents and is not settled, and what of it
/// failed. In memory: an app the system ended tells no failure of what it had asked.
nonisolated struct ChangesState: Equatable, Sendable {
    /// What was asked of each machine's agent, in the order the person asked it.
    var asked: [Machine.ID: [AskedChange]] = [:]

    /// The changes that failed, as the one value a notice shows, until it is put
    /// away: it stays as it is meanwhile, as a notice that is up shows no other.
    var failed: FailedChanges?

    /// What failed since that value was made, oldest first: the next value.
    var failedSince: [FailedChange] = []

    /// A change failed.
    mutating func fail(_ change: FailedChange) {
        failedSince.append(change)
    }

    /// Makes what failed the value a notice shows, unless one is still up.
    mutating func showWhatFailed() {
        guard failed == nil, !failedSince.isEmpty else {
            return
        }

        failed = FailedChanges(failedSince)
        failedSince = []
    }

    /// The agent of a machine answered a request: it is awaited no more, and what it
    /// was refused with is why its change failed, unless that has a reason already.
    ///
    /// - Parameter said: The agent's words for a request it refused, or `nil` for
    ///   one it made.
    mutating func answered(_ request: Int, by machine: Machine.ID, refusing said: String?) {
        guard let index = asked[machine]?.firstIndex(where: { $0.open[request] != nil }) else {
            return
        }

        asked[machine]?[index].open[request] = nil

        if let said, asked[machine]?[index].why == nil {
            asked[machine]?[index].why = .refused(said: RemoteStatus.reason(in: said))
        }
    }
}
