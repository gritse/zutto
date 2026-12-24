//
//  AgentGreeting+Reading.swift
//  Zutto
//

import ZuttoProtocol

extension AgentGreeting {
    /// Reads an agent's answer to `hello` from a connection, a while at most, and
    /// checks it: an agent with no version of the catalog's protocol in common,
    /// whether it says so or the app finds it, is older, when its newest version is
    /// below this app's least, or newer. An agent before 0.1.6 answers this app's
    /// `hello` (3) with a refusal and its own versions (2, or 1 before 0.1.4), and is
    /// older.
    ///
    /// - Returns: What the agent said of itself.
    public static func read(from transport: any WireTransport, within limit: Duration) async throws(CatalogTrouble) -> AgentGreeting {
        let first = await DaemonLine.read(from: transport.received, within: limit)

        guard case .line(let line) = first else {
            throw .noAnswer
        }

        guard let hello = DaemonLine.decoded(CatalogReply.self, from: line) else {
            throw .unreadable
        }

        if let version = hello.catalog, CatalogVersion.current.spoken(with: version) == nil {
            throw version.version < CatalogVersion.current.minVersion ? .olderVersion : .otherVersion
        }

        if let status = hello.status, status != SessionExitStatus.done {
            throw .refused(status: status, message: hello.message ?? "")
        }

        // Every agent that keeps a catalog says its versions: one that says none
        // is older than any.
        guard hello.catalog != nil else {
            throw .olderVersion
        }

        return AgentGreeting(hello)
    }
}
