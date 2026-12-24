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
//
// Every session is looked at now and then (`SessionFactsWatcher`), and one session
// right when its holder says that its shell may be in another folder, as a shell
// with Zutto's script does at each prompt: a tab then follows `cd` at once, and not
// up to a look later. What the shell said is never where it is: that is asked of
// the system, here as at every other look.
//
// A look also says whether a listed program is in front of a session, which is kept
// for when the session is started again (`CatalogKeeper+Programs.swift`). While
// nobody subscribes, a holder that says its shell is at its prompt has its session
// looked at for that alone, and only when a program is kept for it: with Zutto quit,
// a program that ended is so forgotten, and the agent still wakes for nothing else.

extension CatalogKeeper {
    /// Looks at what runs in every session once, and tells what changed.
    func lookAtSessions() {
        guard !isClosed else {
            return
        }

        var changed: [String: CatalogFacts] = [:]

        for session in catalog.sessions {
            changed[session.id] = look(at: session)
        }

        if !changed.isEmpty {
            tellEverySubscriber(.facts(changed))
        }
    }

    /// Looks at what runs in one session right now, and tells what changed: its
    /// holder said that its shell may be in another folder. Only while anyone
    /// subscribes, as every look, but for the program a session has kept; the holder
    /// says so at most a few times a second.
    func lookAtSession(_ session: CatalogSession) {
        guard !isClosed else {
            return
        }

        guard reports.factsWatcher.isWatching else {
            noteProgramUnwatched(in: session)

            return
        }

        guard let now = look(at: session) else {
            return
        }

        tellEverySubscriber(.facts([session.id: now]))
    }

    /// Looks at what runs in a session, and keeps what was found.
    ///
    /// - Returns: What runs in it now, when that is other than what was kept.
    private func look(at session: CatalogSession) -> CatalogFacts? {
        var now = CatalogLimits.kept(holding.holder(at: session.socket).flatMap(reports.lookAtHolder) ?? CatalogFacts())

        if holding.isOutdated(at: session.socket) {
            now.outdated = true
        }

        if let directory = now.directory {
            keep(directory: directory, session: session.id)
        }

        noteProgram(in: session, facts: now)

        guard reports.facts[session.id, default: CatalogFacts()] != now else {
            return nil
        }

        reports.facts[session.id] = now

        return now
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
