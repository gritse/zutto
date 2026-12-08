//
//  CatalogKeeper+Statuses.swift
//  Hangar Agent
//

import HangarRelay

// What the holders tell the agent as their watcher (`HolderStatusWatch`): what the
// program in each session reported of itself and the title, bounded as the snapshot
// needs (`CatalogLimits.kept`), kept in memory, put in a snapshot, and told in `status`
// events, the changes of a moment gathered in one, a title alone after a longer while;
// and the end of a shell, which closes its session once its holder ended too, as a
// window closes its tab when its shell exits.
//
// A holder that ended reported nothing any more; a watch that was lost while its holder
// runs changes nothing, and is dialled again. One that cannot be watched, a holder of
// an agent before 0.6's step 10, reports nothing ever: its session has no status,
// which is no fault.

extension CatalogKeeper {
    /// Takes what the holder of a socket told.
    func heard(_ heard: HolderStatusWatch.Heard, on socket: String) {
        guard !isClosed, let session = catalog.sessions.first(where: { $0.socket == socket }) else {
            return
        }

        switch heard {
        case .status(let told):
            let records = CatalogLimits.kept(told)
            let isNew = reports.statuses[session.id, default: []] != records

            if isNew {
                reports.statuses[session.id] = records.isEmpty ? nil : records
                changed(session.id, isTitle: false)
            }

            track(after: records, isNew: isNew, in: session)

        case .title(let told):
            let title = CatalogLimits.kept(told, bytes: CatalogLimits.titleBytes)

            guard reports.titles[session.id, default: ""] != title else {
                return
            }

            reports.titles[session.id] = title.isEmpty ? nil : title
            changed(session.id, isTitle: true)

        case .shellEnded:
            closeIfItsShellEnded(session)

        case .over:
            if holding.holder(at: socket) == nil, reports.statuses[session.id] != nil {
                reports.statuses[session.id] = nil
                changed(session.id, isTitle: false)
            }

            closeIfItsShellEnded(session)
        }
    }

    /// The `status` event that names every session: after a replay, which has none.
    var everyStatus: CatalogEvent {
        .status(
            catalog.sessions.reduce(into: [:]) { $0[$1.id] = reports.statuses[$1.id] ?? [] },
            titles: catalog.sessions.reduce(into: [:]) { $0[$1.id] = reports.titles[$1.id] ?? "" }
        )
    }

    /// Ends the holders of the sessions that closed, and forgets what was kept of
    /// them.
    func letGo(ofWhatClosedIn events: [CatalogEvent]) {
        for event in events where event.event == CatalogEvent.sessionClosedWord {
            if let session = event.session {
                holding.end(socket: session.socket)
                forget(session.id)
            }
        }
    }

    /// Forgets what was kept beside the catalog of a session it closed.
    func forget(_ id: String) {
        reports.statuses[id] = nil
        reports.titles[id] = nil
        reports.facts[id] = nil
        reports.statusChanged.remove(id)
        reports.titleChanged.remove(id)
        reports.lookups.forget(id)
    }

    /// Tells the change of a session's status or title with the others of the moment:
    /// a status soon, a title alone later.
    private func changed(_ id: String, isTitle: Bool) {
        if isTitle {
            reports.titleChanged.insert(id)
        } else {
            reports.statusChanged.insert(id)
        }

        let pause = isTitle ? reports.titlePause : reports.statusPause

        // A status does not wait for a title's longer pause.
        if reports.statusTelling != nil, isTitle || reports.statusChanged.count > 1 {
            return
        }

        reports.statusTelling?.cancel()
        reports.statusTelling = Task { [weak self] in
            try? await Task.sleep(for: pause)

            guard !Task.isCancelled else {
                return
            }

            self?.tellStatus()
        }
    }

    /// Tells the changes of status not told yet, at once.
    func tellStatusNow() {
        reports.statusTelling?.cancel()
        tellStatus()
    }

    private func tellStatus() {
        reports.statusTelling = nil

        let statuses = reports.statusChanged.filter { catalog.session($0) != nil }
        let titles = reports.titleChanged.filter { catalog.session($0) != nil }

        reports.statusChanged = []
        reports.titleChanged = []

        guard !statuses.isEmpty || !titles.isEmpty, !isClosed else {
            return
        }

        tellEverySubscriber(
            .status(
                statuses.reduce(into: [:]) { $0[$1] = reports.statuses[$1] ?? [] },
                titles: titles.reduce(into: [:]) { $0[$1] = reports.titles[$1] ?? "" }
            )
        )
    }

    /// Closes a session whose holder ended after its shell had ended by itself, with
    /// an exit status, and after it ran long enough. A holder that ended for any other
    /// reason, as the Mac shutting down, leaves its session ended, to be started again.
    private func closeIfItsShellEnded(_ session: CatalogSession) {
        guard session.state == .ended, holding.shellEndedByItself(at: session.socket) else {
            return
        }

        var changed = catalog

        guard let event = changed.close(session: session.id) else {
            return
        }

        log.notice("The shell of session \(session.id) ended by itself with no window: the session is closed")

        _ = commit(changed, events: [event])
    }
}
