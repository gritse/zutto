//
//  CatalogKeeper+Subscribing.swift
//  Zutto Agent
//

import ZuttoRelay

// Subscribing: a Zutto names the revision it has of a catalog, and is told what it
// missed and then each change as it is made, until its connection ends.
//
// What it missed is replayed from the last events the keeper kept, followed by a
// `status` and a `facts` event that name every session, as neither has a revision
// to replay by. A Zutto that names another catalog, or none, a revision the keeper
// does not have yet, or one older than the events it kept, gets a snapshot instead,
// which replaces what it had and has the statuses and titles, followed by a `facts`
// event that names every session. Either comes before the reply.
//
// What runs in the sessions is looked at only while anyone subscribes: the first
// subscriber starts the looks, and the last one that goes stops them. The answer
// waits a moment for the holders' watches to say what their programs report.

/// The last events that changed the catalog, oldest first: the last has the
/// catalog's revision, and each the one after the one before.
struct ReplayLog {
    private(set) var events: [CatalogEvent] = []

    /// How many are kept.
    let length: Int

    init(length: Int) {
        self.length = length
    }

    mutating func keep(_ new: [CatalogEvent]) {
        events += new

        if events.count > length {
            events.removeFirst(events.count - length)
        }
    }
}

extension CatalogKeeper {
    /// Has a connection told every change from here on, after what it missed.
    func subscribe(_ subscriber: any CatalogSubscriber, to request: CatalogRequest) async -> CatalogReply {
        let isFirst = subscribers.isEmpty

        subscribers[ObjectIdentifier(subscriber)] = subscriber

        if let missed = missed(since: request.since, of: request.catalogID) {
            for event in missed {
                subscriber.tell(event)
            }

            subscriber.tell(desk.marked(everyStatus))
        } else {
            subscriber.tell(desk.marked(.snapshot(catalog, statuses: reports.statuses, titles: reports.titles, windows: reports.windows)))
        }

        subscriber.tell(.facts(catalog.sessions.reduce(into: [:]) { $0[$1.id] = reports.facts[$1.id] ?? CatalogFacts() }))

        // What runs in the sessions is looked at from here on, and the first look
        // is told after what the subscriber was told now.
        if isFirst {
            lookAtSessions(true)
        }

        // What the holders' watches say first, after a new agent dialled them, comes
        // before the answer, which a Zutto takes as no news.
        await holding.firstReports(within: reports.firstReportLimit)

        tellStatusNow()

        return .done(id: request.id, revision: catalog.revision)
    }

    /// Tells a subscriber nothing more.
    func unsubscribe(_ subscriber: any CatalogSubscriber) {
        guard subscribers.removeValue(forKey: ObjectIdentifier(subscriber)) != nil else {
            return
        }

        if subscribers.isEmpty {
            lookAtSessions(false)
        }
    }

    /// The events a subscriber with a revision of a catalog missed, in order, or
    /// `nil` when only a snapshot brings it up to date.
    func missed(since revision: Int?, of catalogID: String?) -> [CatalogEvent]? {
        guard let revision, revision > 0, catalogID == catalog.id, revision <= catalog.revision else {
            return nil
        }

        guard revision < catalog.revision else {
            return []
        }

        guard let oldest = recent.events.first?.revision, oldest <= revision + 1 else {
            return nil
        }

        return recent.events.filter { ($0.revision ?? 0) > revision }
    }

    /// Tells every subscriber what changes nothing in the catalog (`status`,
    /// `facts`): it is not kept for one that comes back.
    func tellEverySubscriber(_ event: CatalogEvent) {
        for subscriber in subscribers.values {
            subscriber.tell(event)
        }
    }
}
