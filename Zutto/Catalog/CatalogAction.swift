//
//  CatalogAction.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// Everything that can change what the window knows of a machine's catalog.
nonisolated enum CatalogAction: Equatable, Sendable {
    /// The person asked to try an agent that could not be reached again, or the
    /// agent is known to run now.
    case retry(CatalogMachine)

    /// The agent answered `hello`: the window subscribes, from the revision it has,
    /// and asks again every change that was not answered, with its id.
    ///
    /// - Parameters:
    ///   - seed: What the ids the window makes start from, kept from the first time.
    ///   - build: The build whose folder the sessions' sockets are in.
    ///   - endsAtLogout: Whether the agent said that the sessions on its machine end
    ///     when the person logs out there.
    case connected(CatalogMachine, seed: UUID, build: SessionBuild, endsAtLogout: Bool = false)

    /// The wait before the next try of an agent the window tries again by itself is
    /// over (`CatalogEffect.retryLater`), or this Mac woke from sleep meanwhile.
    case retryDue(CatalogMachine)

    /// This Mac woke from sleep while the agent was waited for to try again: it is
    /// tried at once, and the waits grow again from the first.
    case woke(CatalogMachine)

    /// The connection to the agent stayed for a while (`CatalogHandler.Times.healthy`):
    /// the next one that ends is tried again at once, as a first.
    case stayedConnected(CatalogMachine)

    /// The agent told an event.
    case told(CatalogMachine, CatalogEvent)

    /// The agent answered a request. A request it handed over is asked again of the
    /// next agent and never answered here (`CatalogHandler`).
    case replied(CatalogMachine, CatalogReply)

    /// The agent could not be reached, after a few tries, or the connection to it
    /// ended, for this reason. The window decides whether it is tried again by itself
    /// (`CatalogRetry`); what was asked and not answered is given up when it is not.
    case unreachable(CatalogMachine, CatalogTrouble)

    /// A tab whose holder did not listen a moment ago is to attach again now.
    case reattachDue(WorkspaceTab.ID)
}

nonisolated extension CatalogAction {
    /// The machine the action is about, or `nil` for one about a tab.
    var machine: CatalogMachine? {
        switch self {
        case .retry(let machine), .retryDue(let machine), .woke(let machine), .stayedConnected(let machine), .connected(let machine, _, _, _), .told(let machine, _),
             .replied(let machine, _), .unreachable(let machine, _):
            machine

        case .reattachDue:
            nil
        }
    }
}
