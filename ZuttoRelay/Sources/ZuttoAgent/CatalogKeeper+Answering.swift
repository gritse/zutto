//
//  CatalogKeeper+Answering.swift
//  Zutto Agent
//

import ZuttoRelay

// What the keeper answers on the agent's socket, and the answers under way: a change
// whose holder is awaited after its commit is counted until its reply is handed to
// its connection, so that an agent that hands the catalog over answers it first.

/// How many changes, and starts for the per-build socket, are being answered, each
/// awaiting its holder after its commit, and whoever waits until none is.
@MainActor
struct Answering {
    var count = 0
    var waiters: [CheckedContinuation<Void, Never>] = []
}

extension CatalogKeeper {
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
            return await subscribe(subscriber, to: request)

        case CatalogRequest.claudeSessionsWord:
            guard !isClosed else {
                return .handingOver(id: request.id)
            }

            return await claudeSessions(asked: request)

        case CatalogRequest.settingsWord:
            guard !isClosed else {
                return .handingOver(id: request.id)
            }

            return take(settingsOf: request)

        case CatalogRequest.pushSubscribeWord, CatalogRequest.pushUnsubscribeWord, CatalogRequest.pushTestWord, CatalogRequest.presenceWord,
             CatalogRequest.clientWord:
            guard !isClosed else {
                return .handingOver(id: request.id)
            }

            return await push(request, from: subscriber)

        case CatalogRequest.createWord, CatalogRequest.renameWord, CatalogRequest.setWord,
             CatalogRequest.moveWord, CatalogRequest.closeWord, CatalogRequest.restartWord,
             CatalogRequest.splitWord:
            guard !isClosed else {
                return .handingOver(id: request.id)
            }

            // The sessions from before an update, started again on no connection
            // (`CatalogKeeper+Renewing.swift`); the one it is at is left to it.
            if Self.restartsOutdated(request) {
                return renewOutdated(asked: request)
            }

            if request.ask == CatalogRequest.restartWord, let session = request.session, session == renewals.current {
                return .done(id: request.id, revision: catalog.revision)
            }

            // No session is started while every one is being ended.
            guard !isEndingAll || !Self.startsAHolder(request) else {
                return .notApplicable(id: request.id, "every session of this Mac is being ended")
            }

            return await underWay {
                await change(request)
            }

        case CatalogRequest.endWord:
            guard !isClosed else {
                return .handingOver(id: request.id)
            }

            return await underWay {
                await end(request)
            }

        default:
            return .refused(id: request.id)
        }
    }

    /// Waits until no change is being answered: each answered, and its reply
    /// handed to its connection.
    func answersEnded() async {
        guard answering.count > 0 else {
            return
        }

        await withCheckedContinuation { answering.waiters.append($0) }
    }

    /// Whether a request asks for the sessions from before an update to be started
    /// again: a `restart` with `outdated` that names no session, workspace or
    /// folder.
    nonisolated static func restartsOutdated(_ request: CatalogRequest) -> Bool {
        request.ask == CatalogRequest.restartWord && request.outdated == true
            && request.session == nil && request.workspace == nil && request.folder == nil
    }

    /// Whether a request makes or restarts a session, which starts a holder.
    nonisolated static func startsAHolder(_ request: CatalogRequest) -> Bool {
        request.session != nil && (request.ask == CatalogRequest.createWord || request.ask == CatalogRequest.restartWord)
    }

    /// Answers something that awaits a holder, counted as under way meanwhile.
    func underWay<Answer>(_ answeringIt: () async -> Answer) async -> Answer {
        answering.count += 1

        let answer = await answeringIt()

        answering.count -= 1

        if answering.count == 0 {
            for waiter in answering.waiters {
                waiter.resume()
            }

            answering.waiters = []
        }

        return answer
    }

    /// Applies a change that was asked for and commits it, or answers why not. A
    /// session it adds or restarts gets its holder after that.
    private func change(_ request: CatalogRequest) async -> CatalogReply {
        // Before the change: after it, its holder is asked for at once.
        let input = await resumeLine(for: request)

        var changed = catalog
        let (reply, events) = changed.apply(request, socketFolder: socketFolder)

        guard !events.isEmpty else {
            return reply
        }

        guard commit(changed, events: events) else {
            return .cannotWrite(id: request.id)
        }

        let answer = await hold(events, answering: reply, typing: input)

        // An imported session whose Claude Code never came, its line typed nowhere,
        // has the id taken away again by the look.
        if request.ask == CatalogRequest.createWord, request.claude != nil, let session = request.session {
            look(for: session, after: reports.importLookDelay)
        }

        return answer
    }
}
