//
//  CatalogKeeper.swift
//  Hangar Agent
//

import HangarRelay

/// The catalog as the agent that holds its lock keeps it (`CatalogLock`): it answers
/// what is asked on the agent's socket, one request at a time, and tells every change
/// to whoever subscribed (`CatalogKeeper+Subscribing.swift`).
///
/// A change is applied as a value's work (`Catalog.apply`), and written to the file
/// (`CatalogFile`) before anything is told or answered: what a Hangar heard of is on
/// the disk. A change the file did not take is not made. Its events go to every
/// subscriber, the asker among them, before the asker's reply, so that a Hangar
/// that reads the reply has the change already.
///
/// It keeps no sessions yet: a request that names one is refused as one this agent
/// does not know. What programs reported and what runs in a session are kept
/// beside the catalog, in memory, and are empty until holders are kept.
@MainActor
final class CatalogKeeper {
    /// How many of the last events are kept for a subscriber that comes back.
    nonisolated static let usualReplayLength = 1000

    /// The catalog as it is, and as its file has it.
    private(set) var catalog: Catalog

    /// The last events that changed the catalog, oldest first: the last has the
    /// catalog's revision, and each the one after the one before.
    var recent: [CatalogEvent] = []

    /// Whoever subscribed, by connection.
    var subscribers: [ObjectIdentifier: CatalogConnection] = [:]

    /// What programs in sessions last reported, by the session's id.
    var statuses: [String: [CatalogProgramStatus]] = [:]

    /// What runs in sessions now, by the session's id.
    var facts: [String: CatalogFacts] = [:]

    let replayLength: Int

    private let file: CatalogFile
    private let socketFolder: String
    private let log: SessionLog

    /// Reads the catalog from its file, and writes it back: a new catalog keeps the
    /// id it was made with from its first day.
    ///
    /// - Parameters:
    ///   - socketFolder: The folder a new session's socket goes in, without its last
    ///     slash: the agent's socket's.
    ///   - replayLength: How many of the last events are kept.
    init(file: CatalogFile, socketFolder: String, replayLength: Int = usualReplayLength, log: SessionLog) throws(CatalogFile.Failure) {
        catalog = try file.read()

        try file.write(catalog)

        self.file = file
        self.socketFolder = socketFolder
        self.replayLength = replayLength
        self.log = log
    }

    /// Does what a request asks, tells subscribers what changed, and says what to
    /// answer. `hello` is the connection's own to answer.
    func answer(_ request: CatalogRequest, from connection: CatalogConnection) -> CatalogReply {
        switch request.ask {
        case CatalogRequest.listWord:
            return .list(id: request.id, catalog)

        case CatalogRequest.pingWord:
            return .done(id: request.id, revision: catalog.revision)

        case CatalogRequest.subscribeWord:
            return subscribe(connection, to: request)

        case CatalogRequest.createWord, CatalogRequest.renameWord, CatalogRequest.setWord,
             CatalogRequest.moveWord, CatalogRequest.closeWord:
            return change(request)

        default:
            return .refused(id: request.id)
        }
    }

    /// Applies a change, writes it and tells it, or answers why it was not made.
    private func change(_ request: CatalogRequest) -> CatalogReply {
        guard request.session == nil else {
            return .refused(id: request.id, "this agent keeps no sessions yet")
        }

        var changed = catalog
        let (reply, events) = changed.apply(request, socketFolder: socketFolder)

        guard !events.isEmpty else {
            return reply
        }

        do {
            try file.write(changed)
        } catch {
            log.error("A change to the catalog was not made: its file could not be written (\(error))")

            return .cannotWrite(id: request.id)
        }

        catalog = changed
        tell(events)

        return reply
    }

    /// Keeps events that changed the catalog for a subscriber that comes back, and
    /// tells them to every subscriber.
    private func tell(_ events: [CatalogEvent]) {
        recent += events

        if recent.count > replayLength {
            recent.removeFirst(recent.count - replayLength)
        }

        for connection in subscribers.values {
            for event in events {
                connection.tell(event)
            }
        }
    }
}
