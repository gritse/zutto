//
//  CatalogKeeper+Facts.swift
//  Zutto Agent
//

import ZuttoRelay

// What runs in each session, as a look from outside its holder finds it
// (`ProcessFacts`), and whether its holder runs another copy's program, one from
// before an update (`outdated`, `CatalogKeeper+Renewing.swift`): kept in memory while
// anyone subscribes, told in a `facts` event with every change one look found, and
// forgotten when the last subscriber goes.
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
            var now = CatalogLimits.kept(holding.holder(at: session.socket).flatMap(reports.lookAtHolder) ?? CatalogFacts())

            if holding.isOutdated(at: session.socket) {
                now.outdated = true
            }

            if let directory = now.directory {
                keep(directory: directory, session: session.id)
            }

            guard reports.facts[session.id, default: CatalogFacts()] != now else {
                continue
            }

            reports.facts[session.id] = now
            changed[session.id] = now
        }

        if !changed.isEmpty {
            tellEverySubscriber(.facts(changed))
        }
    }

    /// Looks while anyone subscribes; what was found is forgotten when nobody does.
    func lookAtSessions(_ isOn: Bool) {
        if !isOn {
            reports.facts = [:]
        }

        reports.factsWatcher.watch(isOn)
    }

    /// Keeps the directory a session's shell is in now, without a revision: the file
    /// is written a while later, with every other directory that changed meanwhile.
    func keep(directory: String, session id: String) {
        guard changeWithoutRevision({ $0.keep(directory: directory, session: id) }), reports.directoryWriting == nil else {
            return
        }

        reports.directoryWriting = Task { [weak self, pause = reports.directoryPause] in
            try? await Task.sleep(for: pause)

            guard !Task.isCancelled else {
                return
            }

            self?.writeDirectories()
        }
    }

    func writeDirectories() {
        reports.directoriesWritten()

        do {
            try file.write(catalog)
        } catch {
            log.error("The directories the sessions are in were not written: the catalog's file could not be written (\(error))")
        }
    }
}
