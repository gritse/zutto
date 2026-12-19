//
//  CatalogConnection+Greeting.swift
//  Zutto Agent
//

import ZuttoRelay

// The first line on a connection to the agent's socket: `hello` with the versions the
// asker speaks, answered with the agent's own, or refused.
//
// The hand-over's `hello` is pinned to version 1 for good (`CatalogVersion.handover`),
// which this agent no longer speaks: an asker that speaks that version and none of
// this agent's is answered all the same, with the agent's real versions, so that a newer
// agent can have the catalog handed over and an older Zutto finds another version
// in the answer, as it would in a refusal. Such a connection is taken for `retire`
// and `ping` alone (`CatalogConnection.handsOverOnly`).

extension CatalogConnection {
    /// Answers the first line, and says whether the connection goes on.
    func greet(_ first: DaemonLine.Read) async -> Bool {
        guard case .line(let line) = first else {
            if first == .tooLong {
                send(.refused(id: nil, "a request has at most \(DaemonLine.maxLength) bytes"))
            }

            return false
        }

        let request = DaemonLine.decoded(CatalogRequest.self, from: line)

        // A hello without a version is an asker that speaks no catalog: it is
        // refused, and nothing is guessed for it.
        guard let request, request.ask == CatalogRequest.helloWord, let version = request.version else {
            send(.refused(id: request?.id, "the first line on this socket is hello with a version"))

            return false
        }

        let theirs = CatalogVersion(version: version, minVersion: request.minVersion ?? version)

        if CatalogVersion.current.spoken(with: theirs) == nil, CatalogVersion.handover.spoken(with: theirs) != nil {
            handsOverOnly = true
        }

        guard CatalogVersion.current.spoken(with: theirs) != nil || handsOverOnly else {
            var reply = await hello(to: request)

            reply.status = SessionExitStatus.usage
            reply.message = "no version of the protocol in common"
            send(reply)

            return false
        }

        send(await hello(to: request))

        return true
    }

    /// The answer to a `hello`, with its `id`, and whether the agent's sessions end
    /// at logout where that is looked at.
    func hello(to request: CatalogRequest) async -> CatalogReply {
        var reply = hello

        reply.id = request.id
        reply.endsAtLogout = await logout?.endsAtLogout()

        return reply
    }
}
