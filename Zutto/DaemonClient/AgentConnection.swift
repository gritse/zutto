//
//  AgentConnection.swift
//  Zutto
//

import ZuttoRelay

/// Asks the agent that keeps the catalog who it is, on a connection of its own: the
/// hand-over's `hello`, pinned to version 1 for good, which every agent answers
/// whatever versions it speaks otherwise, and its answer, and the connection is
/// closed.
final class AgentConnection: AgentAsking {
    /// The agent's socket of this build kind.
    let path: String

    private let limit: Duration

    init(path: String, limit: Duration = .seconds(2)) {
        self.path = path
        self.limit = limit
    }

    func hello() async throws(DaemonAskError) -> DaemonHello {
        let line = try await SessionDaemonConnection.exchange(DaemonLine.encoded(CatalogRequest.handoverHello), on: path, within: limit)

        guard let reply = DaemonLine.decoded(CatalogReply.self, from: line) else {
            throw .unreadable
        }

        if let status = reply.status, status != SessionExitStatus.done {
            throw .refused(status: status, message: reply.message ?? "")
        }

        return DaemonHello(build: reply.build, executable: reply.executable, pid: reply.pid, agent: reply.agent, installed: reply.installed)
    }
}
