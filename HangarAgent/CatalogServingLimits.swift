//
//  CatalogServingLimits.swift
//  Hangar Agent
//

import HangarRelay

/// How much the agent's socket takes (`DaemonCatalog`): what keeps one asker that
/// is slow, silent or too eager from holding the agent's memory or anyone else up.
/// A test makes them small.
nonisolated struct CatalogServingLimits: Sendable {
    /// How long a connection has to say `hello`.
    var helloTime = Duration.seconds(5)

    /// How many of the last events are kept for a subscriber that comes back.
    var replayLength = CatalogKeeper.usualReplayLength

    /// How many bytes may wait to be sent to one connection before it is given up:
    /// a subscriber that does not read.
    var sendLimit = DescriptorTransport.usualSendLimit

    /// How many connections are served at once.
    var connections = 64

    /// How many bytes a connection may have sent that were not read yet.
    var backlog = 4 * DaemonLineReader.longLength

    /// How long an agent that hands the catalog over waits for the changes being
    /// answered: longer than a holder may take to listen.
    var handover = Duration.seconds(10)

    static let usual = CatalogServingLimits()
}
