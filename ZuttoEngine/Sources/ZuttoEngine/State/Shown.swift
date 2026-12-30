//
//  Shown.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoSSH

/// What the store's objects say, as plain values made from the state. `Showing`
/// compares one with the one before and writes what differs. What happened is in the
/// state as it was said; here it becomes what a screen is told.
nonisolated struct Shown: Equatable, Sendable {
    var storage = Storage.ready
    var phoneKey = PhoneKey.making

    /// The saved machines, in the order they were added.
    var order: [Machine.ID] = []

    /// The machine that is being tried and is not in the list.
    var tried: Machine.ID?

    /// What each of them shows, the one that is being tried too.
    var machines: [Machine.ID: MachineShown] = [:]

    /// The tabs of the machines that count (`MachineShown.isCounted`), and how many
    /// show which signal. A machine that is listed under two names is in it once:
    /// under the first of its names that counts.
    var counts = TabCounts(tabs: 0)

    /// The tabs with news of those machines: the most urgent first, equal ones in the
    /// list's order.
    var news: [WorkspaceTab.ID] = []

    /// How many tabs need the person on each machine that is connected, for the number on the
    /// icon: a machine that is listed under two names is in it under the one that tells this
    /// phone, as its messages say the number of that one, and with 0 under the other.
    var needsYou: [Machine.ID: Int] = [:]

    var notifications = Notifications()
    var notificationTarget: NotificationTarget?

    /// The changes that failed and are not put away, as the one value a notice shows.
    var failed: FailedChanges?

    init() {}
}

/// Makes what the objects say from the state, a machine at a time, and keeps what it
/// made: a machine of which nothing changed since is not made again, so an action
/// costs what it changed, not the whole list.
nonisolated struct ShownMaker: Sendable {
    /// Everything a machine's part is made from.
    private struct From: Equatable, Sendable {
        let record: MachineRecord
        let connection: ConnectionRecord?
        let catalog: MachineCatalog?
        let directories: [String: String]?
        let seen: [String: SeenOutcome]?
        let saved: SavedList?
        let hostKey: String?
        let isThere: Bool
    }

    /// What a machine adds to the store's sums.
    private struct Part: Equatable, Sendable {
        let news: [TabNews]
        let counts: TabCounts
    }

    private var kept: [Machine.ID: (from: From, shown: MachineShown)] = [:]

    /// The sums as they were made last, and what of: while the machines that count
    /// add the same, they are not made again.
    private var sums: (parts: [Part], counts: TabCounts, news: [WorkspaceTab.ID]) = ([], TabCounts(tabs: 0), [])

    /// - Returns: What the objects are to say, and the machines whose part was made
    ///   anew or says another machine is the same now: only these can differ from
    ///   before.
    mutating func make(_ state: MobileState, isDemo: Bool = false) -> (shown: Shown, made: Set<Machine.ID>) {
        var shown = Shown()
        var made: Set<Machine.ID> = []
        let sameAs = state.sameAs
        var counted: Set<String> = []
        var parts: [Part] = []

        shown.storage = state.machines.storage
        shown.phoneKey = PhoneKey(state.machines.phoneKey)
        shown.failed = state.changes.failed
        shown.order = state.machines.saved.map(\.id)
        shown.tried = state.machines.tried

        for record in state.machines.records {
            let isTold = state.catalog?.machines[record.id.catalog]?.mirror != nil

            let from = From(
                record: record,
                connection: state.connections.records[record.id],
                catalog: state.catalog?.machines[record.id.catalog],
                directories: state.directories[record.id],
                seen: state.seen[state.seenKey(of: record.id)],
                saved: isTold ? nil : state.savedLists[record.id],
                hostKey: state.machines.hostKey(at: record.place),
                isThere: state.isThere
            )

            var machine: MachineShown

            if let known = kept[record.id], known.from == from {
                machine = known.shown
            } else {
                machine = MachineShown(record, in: state)
                made.insert(record.id)
            }

            if machine.sameAs != sameAs[record.id] {
                machine.sameAs = sameAs[record.id]
                made.insert(record.id)
            }

            kept[record.id] = (from, machine)
            shown.machines[record.id] = machine

            // The sums are of the machines that count, each catalog once: under the first of its machines
            // that counts, which is another than the first listed while that one is in trouble. One that is
            // only being tried is none of the list's.
            if record.id != shown.tried, machine.isCounted, let list = machine.list, list.catalog.isEmpty || counted.insert(list.catalog).inserted {
                parts.append(Part(news: list.news, counts: list.counts))
            }
        }

        if kept.count != shown.machines.count {
            kept = kept.filter { shown.machines[$0.key] != nil }
        }

        if parts != sums.parts {
            let news = parts.flatMap(\.news)

            // The most urgent first, and equal ones as the lists have them.
            sums = (
                parts,
                parts.reduce(TabCounts(tabs: 0)) { $0 + $1.counts },
                TabSignal.allCases.reversed().flatMap { signal in news.filter { $0.signal == signal }.map(\.tab) }
            )
        }

        shown.counts = sums.counts
        shown.news = sums.news

        let tellers = state.push.isOn ? state.tellers(sameAs: sameAs) : [:]

        shown.notifications = Notifications(state, tellers: tellers, isDemo: isDemo)
        shown.notificationTarget = state.push.taps.target

        if state.push.isOn {
            shown.needsYou = Self.needsYou(shown, sameAs: sameAs, tellers: tellers)
        }

        return (shown, made)
    }

    /// Of a machine under two names whichever is connected says the number, for the one that
    /// tells.
    private static func needsYou(_ shown: Shown, sameAs: [Machine.ID: Machine.ID], tellers: [Machine.ID: Machine.ID]) -> [Machine.ID: Int] {
        var numbers: [Machine.ID: Int] = [:]

        for (_, names) in Dictionary(grouping: shown.order, by: { sameAs[$0] ?? $0 }) {
            guard let connected = names.first(where: { shown.machines[$0]?.standing == .connected && shown.machines[$0]?.isListFromBefore == false }),
                  let list = shown.machines[connected]?.list else {
                continue
            }

            for name in names {
                numbers[name] = name == tellers[name] ?? name ? list.counts[.needsYou] : 0
            }
        }

        return numbers
    }
}
