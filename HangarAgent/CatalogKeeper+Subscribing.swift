//
//  CatalogKeeper+Subscribing.swift
//  Hangar Agent
//

import HangarRelay

// Subscribing: a Hangar names the revision it has of a catalog, and is told what it
// missed and then each change as it is made, until its connection ends.
//
// What it missed is replayed from the last events the keeper kept, followed by a
// `status` and a `facts` event that name every session, as neither has a revision
// to replay by. A Hangar that names another catalog, or none, a revision the keeper
// does not have yet, or one older than the events it kept, gets a snapshot instead,
// which replaces what it had and has the statuses and titles, followed by a `facts`
// event that names every session. Either comes before the reply.
//
// What runs in the sessions is looked at only while anyone subscribes: the first
// subscriber starts the looks, and the last one that goes stops them.

extension CatalogKeeper {
    /// Has a connection told every change from here on, after what it missed.
    func subscribe(_ subscriber: any CatalogSubscriber, to request: CatalogRequest) -> CatalogReply {
        let isFirst = subscribers.isEmpty

        subscribers[ObjectIdentifier(subscriber)] = subscriber

        if let missed = missed(since: request.since, of: request.catalogID) {
            for event in missed {
                subscriber.tell(event)
            }

            subscriber.tell(everyStatus)
        } else {
            subscriber.tell(.snapshot(catalog, statuses: statuses, titles: titles))
        }

        subscriber.tell(.facts(catalog.sessions.reduce(into: [:]) { $0[$1.id] = facts[$1.id] ?? CatalogFacts() }))

        // What runs in the sessions is looked at from here on, and the first look
        // is told after what the subscriber was told now.
        if isFirst {
            whenSubscribedChanged?(true)
        }

        return .done(id: request.id, revision: catalog.revision)
    }

    /// Tells a subscriber nothing more.
    func unsubscribe(_ subscriber: any CatalogSubscriber) {
        guard subscribers.removeValue(forKey: ObjectIdentifier(subscriber)) != nil else {
            return
        }

        if subscribers.isEmpty {
            whenSubscribedChanged?(false)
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

        guard let oldest = recent.first?.revision, oldest <= revision + 1 else {
            return nil
        }

        return recent.filter { ($0.revision ?? 0) > revision }
    }
}
