//
//  CatalogKeeper+Statuses.swift
//  Zutto Agent
//

import ZuttoRelay

// What the holders tell the agent as their watcher (`HolderStatusWatch`): what the
// program in each session reported of itself, with when each state of a record began
// (`entered`, handed on as the watch says it, and nothing here decided by it: what a phone
// is told is `PushDesk`'s, which hears every report), the
// title, bounded as the snapshot needs (`CatalogLimits.kept`), and whose window shows
// it, kept in memory, put in a snapshot, and told in `status` events, the changes of a
// moment gathered in one, a title alone after a longer while;
// and the end of a shell, which closes its session once its holder ended too, as a
// window closes its tab when its shell exits. When a holder says that its shell may
// be in another folder, that session is looked at right then (`CatalogKeeper+Facts.swift`).
//
// A report that says the records the session has already is told to nobody, in
// whatever order it lists them: a program that reports again moves its record to the
// end of the list, which is no news.
//
// A holder that ended reported nothing any more, and shows no window, which is told at
// once, as it is when its session's end is committed; a watch that was lost while its
// holder runs keeps the status and the title, leaves the window not known, telling
// nothing, and is dialled again. One that cannot be watched, a holder of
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
            let isNew = !Self.areTheSame(reports.statuses[session.id, default: []], records)

            if isNew {
                reports.statuses[session.id] = records.isEmpty ? nil : records
                changed(session.id, .status)
            }

            // Also one that is no news, and the first one of a watch though it is empty: the
            // desk waits for a session whose watch was lost until it hears of it again, and
            // sees a change only after a report before it.
            desk.take(.reported(session: session.id, records: records))
            track(after: records, isNew: isNew, in: session)

        case .title(let told):
            let title = CatalogLimits.kept(told, bytes: CatalogLimits.titleBytes)

            guard reports.titles[session.id, default: ""] != title else {
                return
            }

            reports.titles[session.id] = title.isEmpty ? nil : title
            changed(session.id, .title)

        case .window(let told):
            let zutto = CatalogLimits.kept(told, bytes: CatalogLimits.titleBytes)

            reports.windowLeaving.removeValue(forKey: session.id)?.cancel()

            // No window is told once that has held a while: a Zutto whose
            // connection is lost for a moment does not free the tab it took.
            if zutto.isEmpty, reports.windows[session.id] != "" {
                reports.windowLeaving[session.id] = Task { [weak self, pause = reports.windowPause] in
                    try? await Task.sleep(for: pause)

                    if !Task.isCancelled {
                        self?.windowLeft(session.id)
                    }
                }

                return
            }

            shown(session.id, by: zutto)

        case .shellEnded:
            closeIfItsShellEnded(session)

        case .directoryReported:
            lookAtSession(session)

        case .over:
            desk.take(.watchLost(session: session.id))

            if holding.holder(at: socket) == nil, reports.statuses[session.id] != nil {
                reports.statuses[session.id] = nil
                changed(session.id, .status)
            }

            reports.windowLeaving.removeValue(forKey: session.id)?.cancel()

            // A holder that ended shows no window, at once. One whose watch was
            // lost while it runs is not known until it is watched again, and
            // nothing is told meanwhile.
            if holding.holder(at: socket) == nil {
                if reports.windows[session.id] != nil {
                    shown(session.id, by: "")
                }
            } else {
                reports.windows[session.id] = nil
                reports.windowChanged.remove(session.id)
            }

            closeIfItsShellEnded(session)
        }
    }

    /// Whether two lists say the same records, each as often, in whatever order.
    private static func areTheSame(_ one: [CatalogProgramStatus], _ other: [CatalogProgramStatus]) -> Bool {
        guard one.count == other.count else {
            return false
        }

        var rest = other

        for record in one {
            guard let index = rest.firstIndex(of: record) else {
                return false
            }

            rest.remove(at: index)
        }

        return true
    }

    /// Keeps whose window shows a session, empty for none, and tells it when it changed.
    private func shown(_ id: String, by zutto: String) {
        guard reports.windows[id] != zutto else {
            return
        }

        reports.windows[id] = zutto
        changed(id, .window)
    }

    /// No window has shown a session for the while that is waited.
    private func windowLeft(_ id: String) {
        reports.windowLeaving[id] = nil

        guard !isClosed, catalog.session(id) != nil else {
            return
        }

        shown(id, by: "")
    }

    /// The `status` event that names every session: after a replay, which has none.
    /// Of the windows, it names only the sessions whose holders told them.
    var everyStatus: CatalogEvent {
        .status(
            catalog.sessions.reduce(into: [:]) { $0[$1.id] = reports.statuses[$1.id] ?? [] },
            titles: catalog.sessions.reduce(into: [:]) { $0[$1.id] = reports.titles[$1.id] ?? "" },
            windows: catalog.sessions.reduce(into: [:]) { $0[$1.id] = reports.windows[$1.id] }
        )
    }

    /// Ends the holders of the sessions that closed, and forgets what was kept of
    /// them.
    func letGo(ofWhatClosedIn events: [CatalogEvent]) {
        let programs = reports.programs.count

        for event in events where event.event == CatalogEvent.sessionClosedWord {
            if let session = event.session {
                holding.end(socket: session.socket)
                forget(session.id)
            }
        }

        // One write, however many sessions closed, as a workspace's all do at once.
        if reports.programs.count != programs {
            writePrograms()
        }
    }

    /// A session that ended has no holder, and so no window: told with its end, at
    /// once, whichever of the end and its holder's watch's end comes first.
    func noWindow(inWhatEndedIn events: [CatalogEvent]) {
        for event in events where event.event == CatalogEvent.sessionEndedWord {
            guard let id = event.session?.id else {
                continue
            }

            reports.windowLeaving.removeValue(forKey: id)?.cancel()

            if reports.windows[id] != nil {
                shown(id, by: "")
            }
        }
    }

    /// Forgets what was kept beside the catalog of a session it closed. Its program
    /// is dropped in memory, and whoever calls writes the programs' file.
    private func forget(_ id: String) {
        reports.statuses[id] = nil
        reports.titles[id] = nil
        reports.windows[id] = nil
        reports.windowLeaving.removeValue(forKey: id)?.cancel()
        reports.facts[id] = nil
        reports.statusChanged.remove(id)
        reports.titleChanged.remove(id)
        reports.windowChanged.remove(id)
        reports.lookups.forget(id)
        dropProgram(of: id)
    }

    /// What changed of a session beside the catalog.
    private enum Report {
        case status, title, window
    }

    /// Tells the change of a session's status, title or window with the others of the
    /// moment: a status or a window soon, a title alone later.
    private func changed(_ id: String, _ report: Report) {
        switch report {
        case .status: reports.statusChanged.insert(id)
        case .title: reports.titleChanged.insert(id)
        case .window: reports.windowChanged.insert(id)
        }

        let isTitle = report == .title
        let pause = isTitle ? reports.titlePause : reports.statusPause

        // A status does not wait for a title's longer pause.
        if reports.statusTelling != nil, isTitle || reports.statusChanged.count + reports.windowChanged.count > 1 {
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
        let windows = reports.windowChanged.filter { catalog.session($0) != nil }

        reports.statusChanged = []
        reports.titleChanged = []
        reports.windowChanged = []

        guard !statuses.isEmpty || !titles.isEmpty || !windows.isEmpty, !isClosed else {
            return
        }

        tellEverySubscriber(desk.marked(
            .status(
                statuses.reduce(into: [:]) { $0[$1] = reports.statuses[$1] ?? [] },
                titles: titles.reduce(into: [:]) { $0[$1] = reports.titles[$1] ?? "" },
                windows: windows.reduce(into: [:]) { $0[$1] = reports.windows[$1] }
            )
        ))
    }

    /// Closes a session whose holder ended after its shell had ended by itself, with
    /// an exit status, and after it ran long enough. A holder that ended for any other
    /// reason, as the Mac shutting down, leaves its session ended, to be started again,
    /// and so does one the agent ended to start it again at once (`renewing`).
    private func closeIfItsShellEnded(_ session: CatalogSession) {
        guard session.state == .ended, session.endReason != .renewing, holding.shellEndedByItself(at: session.socket) else {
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
