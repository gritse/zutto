//
//  AgentLine.swift
//  Hangar
//

import HangarRelay

/// One line Hangar Agent sends on a connection after its `hello`: an event it tells
/// whoever subscribed, or the reply to a request.
nonisolated enum AgentLine: Equatable, Sendable {
    case event(CatalogEvent)
    case reply(CatalogReply)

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
