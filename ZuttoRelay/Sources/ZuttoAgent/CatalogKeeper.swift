//
//  CatalogKeeper.swift
//  Zutto Agent
//

import ZuttoRelay

/// The catalog as the agent that holds its lock keeps it (`CatalogLock`): it answers
/// what is asked on the agent's socket and tells every change to whoever subscribed
/// (`CatalogKeeper+Subscribing.swift`).
///
/// Every change, asked for or the agent's own, goes one way (`commit`): written to
/// the file once, kept for a subscriber that comes back, and told, in one synchronous
/// stretch on the main actor, so changes are made one at a time and in the order of
/// their revisions; a change the file did not take is not made. A session's holder
/// is started once its session is written and told, and ended once it is gone
/// (`CatalogKeeper+Holding.swift`). What programs reported, the titles and what runs
/// in a session are kept beside the catalog (`SessionReports`), and so are the listed
/// programs that come back with their tabs (`CatalogKeeper+Programs.swift`). Phones that
/// asked are told when a program needs the person (`CatalogKeeper+Push.swift`).
@MainActor
final class CatalogKeeper {
    /// How many of the last events are kept for a subscriber that comes back.
    nonisolated static let usualReplayLength = 1000

    /// The catalog as it is, and as its file has it.
    private(set) var catalog: Catalog

    /// Whether there was no file when the keeper started: a new catalog. Holders
    /// that run then are none of its own to end.
    let startedWithoutFile: Bool

    /// The last events that changed the catalog (`CatalogKeeper+Subscribing.swift`).
    private(set) var recent: ReplayLog

    /// Whoever subscribed, by itself.
    var subscribers: [ObjectIdentifier: any CatalogSubscriber] = [:]

    /// What is kept beside the catalog, in memory.
    let reports = SessionReports()

    /// What starts and ends the sessions' holders.
    let holding: any SessionHolding

    /// Whether the keeper was closed: it changes nothing any more, so that what
    /// comes back from an await after the daemon let the catalog go is harmless.
    private(set) var isClosed = false

    /// The changes being answered (`CatalogKeeper+Answering.swift`).
    var answering = Answering()

    /// The folder a new session's socket goes in, without its last slash.
    let socketFolder: String

    let log: SessionLog

    let file: CatalogFile

    /// The settings of the Zutto on this Mac, as it last told them, kept beside the
    /// catalog (`CatalogKeeper+Settings.swift`).
    var settings: CatalogSettings

    /// The sessions being started again at the agent's start
    /// (`CatalogKeeper+Restarting.swift`).
    var lostRestarts = LostRestarts()

    /// The sessions from before an update being started again under the agent's own
    /// program (`CatalogKeeper+Renewing.swift`).
    var renewals = SessionRenewals()

    /// Whether every session is being ended (`CatalogKeeper+Ending.swift`): no
    /// session is made or started again meanwhile.
    var isEndingAll = false

    /// The phones that are told when a program needs the person
    /// (`CatalogKeeper+Push.swift`).
    let desk: PushDesk

    /// What starts the agent at login, which ending every session takes away:
    /// none for a daemon on a socket of its own, as in a test.
    var links: any KeeperLinks = NoKeeperLinks()

    /// Reads the catalog from its file, and writes a new one at once, so that it
    /// keeps the id it was made with from its first day; a file that is there is
    /// written again only without the sessions that no workspace has
    /// (`Catalog.removeUnfiled`), the one before it kept as `catalog.json.old`.
    ///
    /// - Parameter socketFolder: The folder a new session's socket goes in, without
    ///   its last slash: the agent's socket's.
    init(
        file: CatalogFile,
        socketFolder: String,
        holding: any SessionHolding,
        replayLength: Int = usualReplayLength,
        log: SessionLog
    ) throws(CatalogFile.Failure) {
        var (catalog, isNew) = try file.load()

        // The sessions an older agent's per-build `start` made are nobody's tabs.
        let hadUnfiled = catalog.removeUnfiled()

        if isNew || hadUnfiled {
            try file.write(catalog)
        }

        if hadUnfiled {
            log.notice("The sessions that no workspace had were taken out of the catalog: their holders are ended")
        }

        self.catalog = catalog
        self.file = file
        self.socketFolder = socketFolder
        self.holding = holding
        recent = ReplayLog(length: replayLength)
        self.log = log
        startedWithoutFile = isNew
        desk = PushDesk(file: file, sessions: Set(catalog.sessions.map(\.id)), log: log)
        settings = Self.readSettings(at: file.place.settings, log: log)
        settings.colors = Self.readColors(at: file.place.colors, log: log)
        take(programsRead: Self.readPrograms(at: file.place.programs, log: log))

        holding.whenHeard = { [weak self] socket, heard in
            self?.heard(heard, on: socket)
        }

        desk.subject = { [weak self] session in
            self?.subject(ofMessageAbout: session)
        }

        // The holders watched from here on, those adopted and those started before
        // any Zutto connects, have the colors told last.
        if let colors = settings.colors {
            holding.restyle(with: colors)
        }

        reports.factsWatcher.look = { [weak self] in
            self?.lookAtSessions()
        }
    }

    /// Makes a changed catalog the catalog: writes it once, keeps its events for a
    /// subscriber that comes back, and tells them to every subscriber; when the file
    /// does not take it, nothing changes. A session it closes is let go of.
    ///
    /// - Parameter events: The events that led to it, one for each revision after
    ///   the catalog's.
    /// - Returns: Whether the change was made.
    func commit(_ changed: Catalog, events: [CatalogEvent]) -> Bool {
        guard !isClosed else {
            return false
        }

        do {
            try file.write(changed)
        } catch {
            log.error("A change to the catalog was not made: its file could not be written (\(error))")

            return false
        }

        catalog = changed
        reports.directoriesWritten()
        recent.keep(events)

        for event in events {
            tellEverySubscriber(event)
        }

        letGo(ofWhatClosedIn: events)
        noWindow(inWhatEndedIn: events)
        keepPrograms(ofWhatEndedIn: events)
        tellNobody(ofWhatEndedIn: events)

        return true
    }

    /// Changes nothing from here on, once a directory that changed is written; what
    /// was being looked for is dropped, and what it ran is ended.
    func close() {
        if reports.directoryWriting != nil {
            writeDirectories()
        }

        reports.close()
        desk.close()
        lostRestarts.cancel()
        renewals.cancel()
        isClosed = true
    }

    /// Changes the catalog without a revision and without an event, for what a
    /// Zutto has from elsewhere: written later (`CatalogKeeper+Facts.swift`).
    ///
    /// - Returns: Whether it changed.
    func changeWithoutRevision(_ changing: (inout Catalog) -> Bool) -> Bool {
        !isClosed && changing(&catalog)
    }
}
