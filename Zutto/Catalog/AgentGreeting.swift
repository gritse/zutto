//
//  AgentGreeting.swift
//  Zutto
//

import ZuttoProtocol

/// What an agent said of itself in its answer to `hello`, beside the versions of the
/// protocol it speaks, which `AgentGreeting.read` checks.
public nonisolated struct AgentGreeting: Equatable, Sendable {
    /// Its build number (`CatalogReply.agent`), or `nil` when it does not say.
    public var agent: Int?

    /// The release it is of (`CatalogReply.agentVersion`), or `nil` when it does not say,
    /// as before 0.1.7, or says what is no version.
    public private(set) var version: String?

    /// Whether the sessions on its machine end once the person logs out there: only
    /// the agent of a Linux machine says so (`CatalogReply.endsAtLogout`).
    public var endsAtLogout = false

    public init(agent: Int? = nil, version: String? = nil, endsAtLogout: Bool = false) {
        self.agent = agent
        self.version = version.flatMap { Self.isVersion($0) ? $0 : nil }
        self.endsAtLogout = endsAtLogout
    }

    /// What the answer to `hello` says.
    init(_ hello: CatalogReply) {
        self.init(agent: hello.agent, version: hello.agentVersion, endsAtLogout: hello.endsAtLogout == true)
    }

    /// The longest a version may be, in bytes.
    private static let longestVersion = 32

    /// Whether the text is one a version has. It comes from another machine and is shown
    /// as it is.
    private static func isVersion(_ text: String) -> Bool {
        (1...longestVersion).contains(text.utf8.count) && text.unicodeScalars.allSatisfy { scalar in
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", ".", "+", "-": true
            default: false
            }
        }
    }
}
