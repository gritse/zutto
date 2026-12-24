//
//  AgentLine.swift
//  Zutto
//

import ZuttoProtocol

/// One line Zutto Agent sends on a connection after its `hello`: an event it tells
/// whoever subscribed, or the reply to a request.
public nonisolated enum AgentLine: Equatable, Sendable {
    case event(CatalogEvent)
    case reply(CatalogReply)

    /// Not a line: the connection ended, for this reason, as the channel saw it. The
    /// last a channel that can tell hands on, as `RemoteAgentChannel` does from how
    /// `ssh` ended.
    case ended(CatalogTrouble)

    /// The line as it was read, or `nil` for one that cannot be read, which is
    /// skipped. An event has `event`; anything else is taken for a reply.
    init?(_ line: [UInt8]) {
        if let event = DaemonLine.decoded(CatalogEvent.self, from: line) {
            self = .event(event)
        } else if let reply = DaemonLine.decoded(CatalogReply.self, from: line) {
            self = .reply(reply)
        } else {
            return nil
        }
    }
}
