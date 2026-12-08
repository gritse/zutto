//
//  CatalogSubscriber.swift
//  Hangar Agent
//

import HangarRelay

/// Whoever the keeper tells the catalog's events (`CatalogKeeper`): a connection to
/// the agent's socket that subscribed, or what a test hands in. Telling never waits:
/// what cannot be sent is the subscriber's to drop.
@MainActor
protocol CatalogSubscriber: AnyObject {
    func tell(_ event: CatalogEvent)
}
