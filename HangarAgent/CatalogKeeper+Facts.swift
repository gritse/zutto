//
//  CatalogKeeper+Facts.swift
//  Hangar Agent
//

import HangarRelay

// What runs in each session, as a look from outside its holder finds it
// (`ProcessFacts`): kept in memory while anyone subscribes, told in a `facts` event
// with every change one look found, and forgotten when the last subscriber goes.
// The directory is kept in the catalog too, without a revision, for where a new
// shell of the session starts.

extension CatalogKeeper {
    /// Looks at what runs in every session once, and tells what changed.
    func lookAtSessions() {
        guard !isClosed else {
            return
        }

        var changed: [String: CatalogFacts] = [:]

        for session in catalog.sessions {
            let now = holding.holder(at: session.socket).flatMap(lookAtHolder) ?? CatalogFacts()

            if let directory = now.directory {
                keep(directory: directory, session: session.id)
            }

            guard facts[session.id, default: CatalogFacts()] != now else {
                continue
            }

            facts[session.id] = now
            changed[session.id] = now
        }

        if !changed.isEmpty {
            tellEverySubscriber(.facts(changed))
        }
    }

    /// Looks while anyone subscribes; what was found is forgotten when nobody does.
    func lookAtSessions(_ isOn: Bool) {
        if !isOn {
            facts = [:]
        }

        factsWatcher.watch(isOn)
    }
}
