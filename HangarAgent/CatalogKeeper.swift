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
/// (`CatalogKeeper+Holding.swift`, `SessionHolding`). What programs reported and what
/// runs in a session are kept beside the catalog, in memory, and are empty until the
/// agent looks at the holders (0.6, step 10).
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

    /// What starts and ends the sessions' holders.
    let holding: any SessionHolding

    /// Whether the keeper was closed: it changes nothing any more, so that what
    /// comes back from an await after the daemon let the catalog go is harmless.
    private(set) var isClosed = false

    /// How many changes, and starts for the per-build socket, are being answered:
    /// each awaits its holder after its commit.
    private var answersUnderWay = 0

    /// Whoever waits until no change is being answered.
    private var answersEndedWaiters: [CheckedContinuation<Void, Never>] = []

    /// The folder a new session's socket goes in, without its last slash.
    let socketFolder: String

    let log: SessionLog

    private let file: CatalogFile

    /// Reads the catalog from its file, and writes a new one at once, so that it
    /// keeps the id it was made with from its first day. A file that is there is
    /// not written again: the one before it stays `catalog.json.old`.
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
        let (catalog, isNew) = try file.load()

        if isNew {
            try file.write(catalog)
        }

        self.catalog = catalog
        self.file = file
        self.socketFolder = socketFolder
        self.holding = holding
        self.replayLength = replayLength
        self.log = log
        startedWithoutFile = isNew
    }

    /// Does what a request asks, tells subscribers what changed, and says what to
    /// answer. `hello` is the connection's own to answer. A session that a change
    /// starts is answered for once its holder listens.
    func answer(_ request: CatalogRequest, from subscriber: any CatalogSubscriber) async -> CatalogReply {
        switch request.ask {
        case CatalogRequest.listWord:
            return .list(id: request.id, catalog)

        case CatalogRequest.pingWord:
            return .done(id: request.id, revision: catalog.revision)

        case CatalogRequest.subscribeWord:
            return subscribe(subscriber, to: request)

        case CatalogRequest.createWord, CatalogRequest.renameWord, CatalogRequest.setWord,
             CatalogRequest.moveWord, CatalogRequest.closeWord, CatalogRequest.restartWord:
            guard !isClosed else {
                return .handingOver(id: request.id)
            }

            return await underWay {
                await change(request)
            }

        default:
            return .refused(id: request.id)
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
            }
        }

        return true
    }

    /// Changes nothing from here on.
    func close() {
        isClosed = true
    }

    /// Waits until no change is being answered: each answered, and its reply
    /// handed to its connection.
    func answersEnded() async {
        guard answersUnderWay > 0 else {
            return
        }

        await withCheckedContinuation { answersEndedWaiters.append($0) }
    }

    /// Answers something that awaits a holder, counted as under way meanwhile.
    func underWay<Answer>(_ answering: () async -> Answer) async -> Answer {
        answersUnderWay += 1

        let answer = await answering()

        answersUnderWay -= 1

        if answersUnderWay == 0 {
            for waiter in answersEndedWaiters {
                waiter.resume()
            }

            answersEndedWaiters = []
        }

        return answer
    }

    /// Tells every subscriber what changes nothing in the catalog (`status`,
    /// `facts`): it is not kept for one that comes back.
    func tellEverySubscriber(_ event: CatalogEvent) {
        for subscriber in subscribers.values {
            subscriber.tell(event)
        }
    }

    /// Applies a change that was asked for and commits it, or answers why not. A
    /// session it adds or restarts gets its holder after that.
    private func change(_ request: CatalogRequest) async -> CatalogReply {
        var changed = catalog
        let (reply, events) = changed.apply(request, socketFolder: socketFolder)

        guard !events.isEmpty else {
            return reply
        }

        guard commit(changed, events: events) else {
            return .cannotWrite(id: request.id)
        }

        return await hold(events, answering: reply)
    }
}
