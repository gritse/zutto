//
//  CatalogAction.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

/// Everything that can change what the window knows of a machine's catalog.
public nonisolated enum CatalogAction: Equatable, Sendable {
    /// The person asked to try an agent that could not be reached again, or to connect
    /// anew to a machine in the list, or the agent is known to run now.
    case retry(CatalogMachine)

    /// The agent answered `hello`: the window subscribes, from the revision it has,
    /// and asks again every change that was not answered, with its id.
    ///
    /// - Parameters:
    ///   - seed: What the ids the window makes start from, kept from the first time.
    ///   - build: The build whose folder the sessions' sockets are in.
    ///   - greeting: What the agent said of itself.
    case connected(CatalogMachine, seed: UUID, build: SessionBuild, greeting: AgentGreeting = AgentGreeting())

    /// The wait before the next try of an agent the window tries again by itself is
    /// over (`CatalogEffect.retryLater`), or this Mac woke from sleep meanwhile.
    case retryDue(CatalogMachine)

    /// This Mac woke from sleep while the agent was waited for to try again: it is
    /// tried at once, and the waits grow again from the first.
    case woke(CatalogMachine)

    /// Nothing came over the connection to the machine for longer than it should take:
    /// after this Mac slept, for a second (`CatalogHandler.WakeCheck`), and
    /// otherwise once the connection was given up for its silence. The machine may not
    /// be reached any more, so its tabs wait. `reached` or `unreachable` follows. Only
    /// a handler with a `wakeCheck` says it.
    case suspected(CatalogMachine)

    /// The machine is reached, whatever its agent does: something came over the
    /// connection that was suspected, or the connection was proven, or made anew, and
    /// the agent there does not answer. Its tabs do not wait for that agent. Only a
    /// handler with a `wakeCheck` says it.
    ///
    /// - Parameter isSameConnection: Whether it is over the connection from before, so
    ///   that a tab whose own connection rode it goes on with that.
    case reached(CatalogMachine, isSameConnection: Bool)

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

    /// The app is left, or lets go of the machine to make its way to it anew: the
    /// connection to its agent is ended, a wait for the next try is dropped, and what
    /// was asked and not answered is given up. What the window showed of it stays.
    /// From then on the machine takes no other action and nothing is connected to,
    /// until `returned`. A second one changes nothing. An app the system stops soon
    /// after it is left sends it; the Mac's, which runs on, never does.
    ///
    /// A machine whose way waits for the person (`CatalogTrouble.needsThePerson`) has
    /// its connection ended too and is otherwise left as it is, not counted as left:
    /// `returned` is no try of the person's, and does nothing for it.
    ///
    /// Only the actions are kept from a machine that was left. What an app writes
    /// into the state itself is not (`MachineCatalog.ask`, `claudeListing`): it asks
    /// nothing of a machine it left, as the return would ask it of the agent then,
    /// whatever time has passed.
    case left(CatalogMachine)

    /// The app is back at a machine it left: its agent is connected to anew, the
    /// tries counted from the first, and the window subscribes from the revision it
    /// has. For a machine that was not left it does nothing, so it may be sent at any
    /// time, and twice. Nor does it for one that waits for the person: an app that
    /// wants such a machine asked again at a return, as after a login the machine
    /// refused, when the person may have put the key there meanwhile, sends `retry`
    /// for it itself, and decides how often.
    case returned(CatalogMachine)
}

nonisolated extension CatalogAction {
    /// The machine the action is about.
    public var machine: CatalogMachine {
        switch self {
        case .retry(let machine), .retryDue(let machine), .woke(let machine), .suspected(let machine), .reached(let machine, _), .stayedConnected(let machine), .connected(let machine, _, _, _), .told(let machine, _),
             .replied(let machine, _), .unreachable(let machine, _), .left(let machine), .returned(let machine):
            machine
        }
    }
}
