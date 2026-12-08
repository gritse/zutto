//
//  CatalogHandler+Times.swift
//  Hangar
//

extension CatalogHandler {
    /// How long and how often the handler tries.
    nonisolated struct Times: Equatable, Sendable {
        /// The pause between two tries to connect.
        var pause = Duration.milliseconds(500)

        /// How many tries in a row may fail before the agent counts as not reached:
        /// enough to ride out a hand-over, which takes the socket away for a while.
        var tries = 30

        /// How long a tab waits before it attaches again to a holder that did not
        /// listen yet.
        var reattach = Duration.milliseconds(250)

        /// How long a request may go unanswered before the connection is given up:
        /// longer than a holder takes to start, which a `create` waits for.
        var answer = Duration.seconds(30)

        /// When a connection that ended is made again by itself.
        var reconnects = Reconnecting.always

        /// How long the handler waits before it connects again by itself after a
        /// hand-over, so that a newer agent has the catalog.
        var handOverPause = Duration.seconds(1)

        /// How many connections may be made again by themselves after a hand-over
        /// within `handOverWindow`: an agent that keeps ending them is said.
        var handOversAtMost = 3

        var handOverWindow = Duration.seconds(600)

        /// What another Mac's agent is tried with: once, and again by itself only
        /// after a hand-over.
        static let remoteMac = Times(tries: 1, reconnects: .afterHandOver)
    }

    /// When a connection that ended is made again by itself.
    nonisolated enum Reconnecting: Equatable, Sendable {
        /// Whatever ended it, a limited number of tries in a row: this Mac's agent,
        /// on its socket, which a hand-over takes away for a while.
        case always

        /// Only when the agent ended it as handing over, once in a row: another
        /// Mac's, whose connection lasts as long as `ssh`'s.
        case afterHandOver
    }
}
