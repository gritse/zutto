//
//  CatalogKeeper+Statuses.swift
//  Hangar Agent
//

import HangarRelay

// What the holders tell the agent as their watcher (`HolderStatusWatch`): what the
// program in each session reported of itself and the title, kept in memory, put in a
// snapshot, and told in `status` events, the changes of a moment gathered in one;
// and the end of a shell, which closes its session once its holder ended too, as a
// window closes its tab when its shell exits.
//
// A holder that ended reported nothing any more. One that cannot be watched, a
// holder of an agent before 0.6's step 10, reports nothing ever: its session has no
// status, which is no fault.

extension CatalogKeeper {
    /// Takes what the holder of a socket told.
    func heard(_ heard: HolderStatusWatch.Heard, on socket: String) {
        guard !isClosed, let session = catalog.sessions.first(where: { $0.socket == socket }) else {
            return
        }

        switch heard {
        case .status(let records):
            let isNew = statuses[session.id, default: []] != records

            if isNew {
                statuses[session.id] = records.isEmpty ? nil : records
                changedStatus(of: session.id)
            }

            // Claude Code idle again may be in a new session: `/clear` starts one
            // without changing what it reports.
            if isNew || records.contains(where: { $0.id.isEmpty && $0.state == "idle" }) {
                whenStatusHeard?(session.id)
            }

        case .title(let title):
            guard titles[session.id, default: ""] != title else {
                return
            }

            titles[session.id] = title.isEmpty ? nil : title
            changedStatus(of: session.id)

        case .shellEnded:
            closeIfItsShellEnded(session)

        case .over:
            if statuses[session.id] != nil {
                statuses[session.id] = nil
                changedStatus(of: session.id)
            }

            closeIfItsShellEnded(session)
        }
    }

    /// The `status` event that names every session: after a replay, which has none.
    var everyStatus: CatalogEvent {
        .status(
            catalog.sessions.reduce(into: [:]) { $0[$1.id] = statuses[$1.id] ?? [] },
            titles: catalog.sessions.reduce(into: [:]) { $0[$1.id] = titles[$1.id] ?? "" }
        )
    }

    /// Forgets what was kept beside the catalog of a session it closed.
    func forget(_ id: String) {
        statuses[id] = nil
        titles[id] = nil
        facts[id] = nil
        statusChanged.remove(id)
        whenSessionClosed?(id)
    }

    /// Tells the change of a session's status or title with the others of the moment.
    private func changedStatus(of id: String) {
        statusChanged.insert(id)

        guard statusTelling == nil else {
            return
        }

        statusTelling = Task { [weak self, statusPause] in
            try? await Task.sleep(for: statusPause)

            guard !Task.isCancelled else {
                return
            }

            self?.tellStatus()
        }
    }

    private func tellStatus() {
        statusTelling = nil

        let changed = statusChanged.filter { catalog.session($0) != nil }

        statusChanged = []

        guard !changed.isEmpty, !isClosed else {
            return
        }

        tellEverySubscriber(
            .status(
                changed.reduce(into: [:]) { $0[$1] = statuses[$1] ?? [] },
                titles: changed.reduce(into: [:]) { $0[$1] = titles[$1] ?? "" }
            )
        )
    }

    /// Closes a session whose holder ended after its shell had ended by itself, with
    /// an exit status. A holder that ended for any other reason, as the Mac shutting
    /// down, leaves its session ended, to be started again.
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
