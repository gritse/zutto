//
//  CatalogTrouble.swift
//  Hangar
//

/// Why a machine's agent could not be reached, the last time it was tried: what the
/// window's note says (`CatalogNote`), and what a machine's standing will say of it.
nonisolated enum CatalogTrouble: Equatable, Sendable {
    /// Nobody listens on the agent's socket, as the system said it.
    case notListening(String)

    /// The agent took the connection and did not answer `hello` in time.
    case noAnswer

    /// What the agent answered cannot be read.
    case unreadable

    /// The agent refused the connection, with this status and message: as a `hello`
    /// with no version in common.
    case refused(status: Int32, message: String)

    /// The agent ended the connection, and none answered on the tries after it.
    case connectionEnded

    /// A request went unanswered for too long: the connection was given up.
    case noReply

    /// What an asking error says of the agent.
    init(_ error: DaemonAskError) {
        switch error {
        case .notReached(let reason): self = .notListening(reason)
        case .noAnswer: self = .noAnswer
        case .unreadable: self = .unreadable
        case .refused(let status, let message): self = .refused(status: status, message: message)
        }
    }
}
