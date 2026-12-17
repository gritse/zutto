//
//  AgentGreeting.swift
//  Zutto
//

import ZuttoRelay

/// What an agent said of itself in its answer to `hello`, beside the versions of the
/// protocol it speaks, which `AgentChannel.greet` checks.
nonisolated struct AgentGreeting: Equatable, Sendable {
    /// Its build number (`CatalogReply.agent`), or `nil` when it does not say.
    var agent: Int?

    /// Whether the sessions on its machine end once the person logs out there: only
    /// the agent of a Linux machine says so (`CatalogReply.endsAtLogout`).
    var endsAtLogout = false

    init(agent: Int? = nil, endsAtLogout: Bool = false) {
        self.agent = agent
        self.endsAtLogout = endsAtLogout
    }

    /// What the answer to `hello` says.
    init(_ hello: CatalogReply) {
        self.init(agent: hello.agent, endsAtLogout: hello.endsAtLogout == true)
    }
}
