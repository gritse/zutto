//
//  ChangesState.swift
//  ZuttoEngine
//

internal import ZuttoProtocol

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

    /// How many changes failed in this run: each has the next number as its id, so
    /// that two that read the same are two.
    var failures = 0

    /// A change failed.
    mutating func fail(_ what: FailedChange.What, about label: String?, on machine: Machine.ID, _ why: FailedChange.Why) {
        failures += 1
        failedSince.append(FailedChange(id: failures, machine: machine, what: what, label: label, why: why))
    }

    /// Makes what failed the value a notice shows, unless one is still up.
    mutating func showWhatFailed() {
        guard failed == nil, !failedSince.isEmpty else {
            return
        }

        failed = FailedChanges(failedSince)
        failedSince = []
    }

    /// The request of this number that a machine's agent is still awaited for, or
    /// `nil` when none of the person's is.
    func awaited(_ request: Int, of machine: Machine.ID) -> CatalogRequest? {
        asked[machine]?.lazy.compactMap { $0.open[request] }.first
    }

    /// The agent of a machine answered a request: it is awaited no more, and why it
    /// was not made is why its change failed, unless that has a reason already.
    ///
    /// - Parameters:
    ///   - why: Why the agent did not make it, or `nil` for one it made.
    ///   - tab: What the list calls the tab the request made, when it was made and
    ///     only its session did not start: the change is a failed start then, about
    ///     that tab, and leaves no workspace to close.
    mutating func answered(_ request: Int, by machine: Machine.ID, failing why: FailedChange.Why?, startOf tab: String? = nil) {
        guard let index = asked[machine]?.firstIndex(where: { $0.open[request] != nil }) else {
            return
        }

        asked[machine]?[index].open[request] = nil

        guard let why, asked[machine]?[index].why == nil else {
            return
        }

        asked[machine]?[index].why = why

        if let tab {
            asked[machine]?[index].what = .start
            asked[machine]?[index].label = tab
            asked[machine]?[index].madeWorkspace = nil
        }
    }
}
