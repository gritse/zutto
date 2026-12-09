//
//  CatalogKeeper+Tracking.swift
//  Hangar Agent
//

import HangarRelay

// The program that runs in each session, as its tracker tells it
// (`SessionProgramTracking`): looked for a moment after a report that asks for it, one
// look at a time for each session, and what was found written into the catalog with a
// revision. A restarted session has the line that brings it back typed into its new
// shell, worked out before the restart is made, so that its holder is asked for at
// once after the commit, and so has a new session that imports one (`CatalogKeeper+Answering.swift`).

extension CatalogKeeper {
    /// Has the program of a session looked for, when the report asks for it.
    func track(after records: [CatalogProgramStatus], isNew: Bool, in session: CatalogSession) {
        let tracking = reports.tracking

        guard tracking.asks(after: records, isNew: isNew, in: session) else {
            return
        }

        let id = session.id

        reports.lookups.look(for: id, after: tracking.delay) { [weak self] in
            guard let found = await tracking.find(looking: { self?.trackedSession(id) }) else {
                return
            }

            self?.take(found)
        }
    }

    /// The line a restarted session's new shell is typed, or `nil`: for a `restart`
    /// of a session that ended, unless the asker or the settings of the Hangar on
    /// this Mac say not to resume, and for a `create` of a session that brings a
    /// Claude Code session over (an import), always, as the person asked for it.
    func resumeLine(for request: CatalogRequest) async -> String? {
        if request.ask == CatalogRequest.createWord, let claude = request.claude, let id = request.session, catalog.session(id) == nil {
            let imported = CatalogSession(id: id, socket: "", workspace: request.workspace, claude: CatalogClaude(id: claude.id))

            return await reports.tracking.resumeLine(for: imported)
        }

        guard request.ask == CatalogRequest.restartWord, request.resume != false, settings.resumesClaude,
            let id = request.session, let session = catalog.session(id), session.state == .ended
        else {
            return nil
        }

        return await reports.tracking.resumeLine(for: session)
    }

    private func trackedSession(_ id: String) -> TrackedSession? {
        guard !isClosed, let session = catalog.session(id), let holder = holding.holder(at: session.socket) else {
            return nil
        }

        return TrackedSession(session: session, facts: reports.lookAtHolder(holder), isReporting: reports.statuses[id] != nil)
    }

    private func take(_ found: CatalogSession) {
        var changed = catalog

        guard let event = changed.set(trackedIn: found) else {
            return
        }

        log.notice("What runs in session \(found.id) was found, and written")

        _ = commit(changed, events: [event])
    }
}
