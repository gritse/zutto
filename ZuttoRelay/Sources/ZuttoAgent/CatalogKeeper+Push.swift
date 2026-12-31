//
//  CatalogKeeper+Push.swift
//  Zutto Agent
//

import ZuttoRelay

// The phones that are told when a program needs the person (`PushDesk`): the keeper hands the
// desk what the holders' watches say and which sessions end, answers what a phone asks, and
// says what a message is about. It decides nothing of it.

extension CatalogKeeper {
    /// Answers what a phone asks of its messages, and an app that says something of itself.
    func push(_ request: CatalogRequest, from subscriber: any CatalogSubscriber) async -> CatalogReply {
        switch request.ask {
        case CatalogRequest.pushSubscribeWord:
            return desk.subscribe(request, revision: catalog.revision)

        case CatalogRequest.pushUnsubscribeWord:
            return desk.unsubscribe(request, revision: catalog.revision)

        case CatalogRequest.presenceWord:
            return desk.presence(request, on: subscriber, revision: catalog.revision)

        case CatalogRequest.clientWord:
            return desk.client(request, on: subscriber, revision: catalog.revision)

        default:
            return await desk.test(request, revision: catalog.revision)
        }
    }

    /// What a message about a session is about, as it is now.
    func subject(ofMessageAbout id: String) -> PushSubject? {
        guard let session = catalog.session(id) else {
            return nil
        }

        return PushSubject(
            catalog: catalog.id,
            session: session,
            workspace: catalog.workspaces.first { $0.id == session.workspace },
            title: reports.titles[id],
            app: reports.statuses[id]?.first { $0.id.isEmpty }?.app
        )
    }

    /// The sessions these events end or close have nothing to tell any more.
    func tellNobody(ofWhatEndedIn events: [CatalogEvent]) {
        for event in events where event.event == CatalogEvent.sessionEndedWord || event.event == CatalogEvent.sessionClosedWord {
            if let id = event.session?.id {
                desk.take(.ended(session: id))
            }
        }
    }
}
