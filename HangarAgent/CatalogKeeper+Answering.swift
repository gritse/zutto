//
//  CatalogKeeper+Answering.swift
//  Hangar Agent
//

import HangarRelay

// What the keeper answers on the agent's socket, and the answers under way: a change
// whose holder is awaited after its commit is counted until its reply is handed to
// its connection, so that an agent that hands the catalog over answers it first.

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
