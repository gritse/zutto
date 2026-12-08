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
/// It keeps no sessions yet: a request that names one is refused as one this agent
/// does not know. What programs reported and what runs in a session are kept
/// beside the catalog, in memory, and are empty until holders are kept.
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

    let replayLength: Int

    private let file: CatalogFile
    private let socketFolder: String
    private let log: SessionLog

    /// Reads the catalog from its file, and writes a new one at once, so that it
    /// keeps the id it was made with from its first day. A file that is there is
    /// not written again: the one before it stays `catalog.json.old`.
    ///
    /// - Parameters:
    ///   - socketFolder: The folder a new session's socket goes in, without its last
    ///     slash: the agent's socket's.
    ///   - replayLength: How many of the last events are kept.
    init(file: CatalogFile, socketFolder: String, replayLength: Int = usualReplayLength, log: SessionLog) throws(CatalogFile.Failure) {
        let (catalog, isNew) = try file.load()

        if isNew {
            try file.write(catalog)
        }

        self.catalog = catalog
        self.file = file
        self.socketFolder = socketFolder
        self.replayLength = replayLength
        self.log = log
        startedWithoutFile = isNew
    }

    /// Does what a request asks, tells subscribers what changed, and says what to
    /// answer. `hello` is the connection's own to answer.
    func answer(_ request: CatalogRequest, from subscriber: any CatalogSubscriber) -> CatalogReply {
        switch request.ask {
        case CatalogRequest.listWord:
            return .list(id: request.id, catalog)

        case CatalogRequest.pingWord:
            return .done(id: request.id, revision: catalog.revision)

        case CatalogRequest.subscribeWord:
            return subscribe(subscriber, to: request)

        case CatalogRequest.createWord, CatalogRequest.renameWord, CatalogRequest.setWord,
             CatalogRequest.moveWord, CatalogRequest.closeWord:
            return change(request)

        default:
            return .refused(id: request.id)
        }
    }

    /// Makes a changed catalog the catalog: writes it once, keeps its events for a
    /// subscriber that comes back, and tells them to every subscriber. When the file
    /// does not take it, nothing changes and nobody is told.
    ///
    /// - Parameter events: The events that led to it, one for each revision after
    ///   the catalog's.
    /// - Returns: Whether the change was made.
    func commit(_ changed: Catalog, events: [CatalogEvent]) -> Bool {
        do {
            try file.write(changed)
        } catch {
            log.error("A change to the catalog was not made: its file could not be written (\(error))")

            return false
        }

        catalog = changed
        recent += events

        if recent.count > replayLength {
            recent.removeFirst(recent.count - replayLength)
        }

        for event in events {
            tellEverySubscriber(event)
        }

        return true
    }

    /// Tells every subscriber what changes nothing in the catalog (`status`,
    /// `facts`): it is not kept for one that comes back.
    func tellEverySubscriber(_ event: CatalogEvent) {
        for subscriber in subscribers.values {
            subscriber.tell(event)
        }
    }

    /// Applies a change that was asked for and commits it, or answers why not.
    private func change(_ request: CatalogRequest) -> CatalogReply {
        guard request.session == nil else {
            return .refused(id: request.id, "this agent keeps no sessions yet")
        }

        var changed = catalog
        let (reply, events) = changed.apply(request, socketFolder: socketFolder)

        guard !events.isEmpty else {
            return reply
        }

        return commit(changed, events: events) ? reply : .cannotWrite(id: request.id)
    }
}
