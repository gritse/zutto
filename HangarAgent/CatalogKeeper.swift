//
//  CatalogKeeper.swift
//  Hangar Agent
//

import HangarRelay

/// The catalog as the agent that holds its lock keeps it (`CatalogLock`): it answers
/// what is asked on the agent's socket and tells every change to whoever subscribed
/// (`CatalogKeeper+Subscribing.swift`).
///
/// Every change, asked for or the agent's own, goes one way (`commit`): written to
/// the file (`CatalogFile`) once, kept for a subscriber that comes back, and told,
/// all in one synchronous stretch on the main actor, so changes are made one at a
/// time and in the order of their revisions. What a Hangar heard of is on the disk;
/// a change the file did not take is not made. The asker of a change is told it
/// before its reply, when it subscribed, as every subscriber is.
///
/// A session has a holder, which the keeper has started once the session is in the
/// catalog, written and told, and ended once it is gone from it
/// (`CatalogKeeper+Holding.swift`, `SessionHolding`). What programs reported, the
/// titles and what runs in a session are kept beside the catalog, in memory: the
/// holders tell the first two to the agent as their watcher
/// (`CatalogKeeper+Statuses.swift`), and the agent looks for the third while anyone
/// subscribes (`SessionFactsWatcher`). Where a session's shell is in is kept in the
/// catalog without a revision, and written a while after it changed.
@MainActor
final class CatalogKeeper {
    /// How many of the last events are kept for a subscriber that comes back.
    nonisolated static let usualReplayLength = 1000

    /// The catalog as it is, and as its file has it.
    private(set) var catalog: Catalog

    /// Whether there was no file when the keeper started: a new catalog. Holders
    /// that run then are none of its own to end.
    let startedWithoutFile: Bool

    /// The last events that changed the catalog, oldest first: the last has the
    /// catalog's revision, and each the one after the one before.
    private(set) var recent: [CatalogEvent] = []

    /// Whoever subscribed, by itself.
    var subscribers: [ObjectIdentifier: any CatalogSubscriber] = [:]

    /// What programs in sessions last reported, by the session's id.
    var statuses: [String: [CatalogProgramStatus]] = [:]

    /// What runs in sessions now, by the session's id.
    var facts: [String: CatalogFacts] = [:]

    /// The titles of the sessions' terminals, by the session's id.
    var titles: [String: String] = [:]

    /// The sessions whose status or title changed since the last `status` event.
    var statusChanged: Set<String> = []

    /// Tells the `status` event, a moment after the first change that is not told.
    var statusTelling: Task<Void, Never>?

    /// How long changes of status are gathered into one `status` event.
    var statusPause = Duration.milliseconds(100)

    /// Is told whether anyone subscribes, when that changes.
    var whenSubscribedChanged: (@MainActor (Bool) -> Void)?

    /// Is told that the program in a session reported something new.
    var whenStatusHeard: (@MainActor (String) -> Void)?

    /// Is told that a session is gone from the catalog.
    var whenSessionClosed: (@MainActor (String) -> Void)?

    /// The looks at what runs in the sessions, while anyone subscribes.
    let factsWatcher = SessionFactsWatcher()

    /// The questions to Claude Code about the sessions it runs in.
    let claudeLookup = ClaudeLookup()

    /// What tells what runs in a holder's terminal; a test hands in its own.
    var lookAtHolder: @MainActor (HolderProcess) -> CatalogFacts? = { ProcessFacts.of(holder: $0.pid) }

    /// How long after a session's directory changed the file is written.
    var directoryPause = Duration.seconds(5)

    /// Writes the directories that changed, a while after the first.
    private var directoryWriting: Task<Void, Never>?

    let replayLength: Int

    /// What starts and ends the sessions' holders.
    let holding: any SessionHolding

    /// Whether the keeper was closed: it changes nothing any more, so that what
    /// comes back from an await after the daemon let the catalog go is harmless.
    private(set) var isClosed = false

    /// How many changes, and starts for the per-build socket, are being answered:
    /// each awaits its holder after its commit.
    var answersUnderWay = 0

    /// Whoever waits until no change is being answered.
    var answersEndedWaiters: [CheckedContinuation<Void, Never>] = []

    /// The folder a new session's socket goes in, without its last slash.
    let socketFolder: String

    let log: SessionLog

    private let file: CatalogFile

    /// Reads the catalog from its file, and writes a new one at once, so that it
    /// keeps the id it was made with from its first day. A file that is there is
    /// not written again, unless it had sessions that no workspace has
    /// (`Catalog.removeUnfiled`): the one before it stays `catalog.json.old`.
    ///
    /// - Parameters:
    ///   - socketFolder: The folder a new session's socket goes in, without its last
    ///     slash: the agent's socket's.
    ///   - holding: What starts and ends the sessions' holders.
    ///   - replayLength: How many of the last events are kept.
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
        self.replayLength = replayLength
        self.log = log
        startedWithoutFile = isNew

        holding.whenHeard = { [weak self] socket, heard in
            self?.heard(heard, on: socket)
        }

        factsWatcher.look = { [weak self] in
            self?.lookAtSessions()
        }

        whenSubscribedChanged = { [weak self] isOn in
            self?.lookAtSessions(isOn)
        }

        whenStatusHeard = { [weak self] id in
            self?.lookForClaude(in: id)
        }

        whenSessionClosed = { [weak self] id in
            self?.claudeLookup.forget(id)
        }
    }

    /// Makes a changed catalog the catalog: writes it once, keeps its events for a
    /// subscriber that comes back, and tells them to every subscriber. When the file
    /// does not take it, nothing changes and nobody is told. The holder of a session
    /// it closes is told to end.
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
        directoryWriting?.cancel()
        directoryWriting = nil
        recent += events

        if recent.count > replayLength {
            recent.removeFirst(recent.count - replayLength)
        }

        for event in events {
            tellEverySubscriber(event)
        }

        for event in events where event.event == CatalogEvent.sessionClosedWord {
            if let session = event.session {
                holding.end(socket: session.socket)
                forget(session.id)
            }
        }

        return true
    }

    /// Changes nothing from here on, once a directory that changed is written.
    func close() {
        if directoryWriting != nil {
            writeDirectories()
        }

        statusTelling?.cancel()
        factsWatcher.watch(false)
        isClosed = true
    }

    /// Keeps the directory a session's shell is in now, without a revision: the file
    /// is written a while later, with every other directory that changed meanwhile.
    func keep(directory: String, session id: String) {
        guard !isClosed, catalog.keep(directory: directory, session: id) else {
            return
        }

        guard directoryWriting == nil else {
            return
        }

        directoryWriting = Task { [weak self, directoryPause] in
            try? await Task.sleep(for: directoryPause)

            guard !Task.isCancelled else {
                return
            }

            self?.writeDirectories()
        }
    }

    private func writeDirectories() {
        directoryWriting?.cancel()
        directoryWriting = nil

        do {
            try file.write(catalog)
        } catch {
            log.error("The directories the sessions are in were not written: the catalog's file could not be written (\(error))")
        }
    }

    /// Tells every subscriber what changes nothing in the catalog (`status`,
    /// `facts`): it is not kept for one that comes back.
    func tellEverySubscriber(_ event: CatalogEvent) {
        for subscriber in subscribers.values {
            subscriber.tell(event)
        }
    }

}
