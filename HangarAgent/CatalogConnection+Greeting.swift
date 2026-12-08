//
//  CatalogConnection+Greeting.swift
//  Hangar Agent
//

import HangarRelay

// The first line on a connection to the agent's socket: `hello` with the versions the
// asker speaks, answered with the agent's own, or refused.

extension CatalogConnection {
    /// Answers the first line, and says whether the connection goes on.
    func greet(_ first: DaemonLine.Read) -> Bool {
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

        guard CatalogVersion.current.spoken(with: theirs) != nil else {
            var reply = hello(to: request)

            reply.status = SessionExitStatus.usage
            reply.message = "no version of the protocol in common"
            send(reply)

            return false
        }

        send(hello(to: request))

        return true
    }

    /// The answer to a `hello`, with its `id`.
    func hello(to request: CatalogRequest) -> CatalogReply {
        var reply = hello

        reply.id = request.id

        return reply
    }
}
