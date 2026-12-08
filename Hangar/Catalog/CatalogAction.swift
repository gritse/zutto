//
//  CatalogAction.swift
//  Hangar
//

import Foundation
import HangarRelay

/// Everything that can change what the window knows of a machine's catalog.
nonisolated enum CatalogAction: Equatable, Sendable {
    /// The window takes the machine's workspaces from its catalog from now on, and
    /// connects to its agent.
    case begin(CatalogMachine)

    /// The person asked to try an agent that could not be reached again, or the
    /// agent is known to run now.
    case retry(CatalogMachine)

    /// The agent answered `hello`: the window subscribes, from the revision it has.
    ///
    /// - Parameters:
    ///   - seed: What the ids the window makes start from, kept from the first time.
    ///   - build: The build whose folder the sessions' sockets are in.
    case connected(CatalogMachine, seed: UUID, build: SessionBuild)

    /// The agent told an event.
    case told(CatalogMachine, CatalogEvent)

    /// The agent answered a request. A request it handed over is asked again of the
    /// next agent and never answered here (`CatalogHandler`).
    case replied(CatalogMachine, CatalogReply)

    /// The agent could not be reached, after a few tries, for this reason. What was
    /// asked and not answered is given up.
    case unreachable(CatalogMachine, message: String)
}
