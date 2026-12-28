//
//  CatalogHandler+Times.swift
//  Zutto
//

extension CatalogHandler {
    /// How long and how often the handler tries.
    public nonisolated struct Times: Equatable, Sendable {
        /// The pause between two tries to connect.
        var pause: Duration

        /// How many tries in a row may fail before the agent counts as not reached:
        /// enough to ride out a hand-over, which takes the socket away for a while.
        var tries: Int

        /// How long a request may go unanswered before the connection is given up:
        /// longer than a holder takes to start, which a `create` waits for.
        var answer: Duration

        /// When a connection that ended is made again by the handler itself.
        var reconnects: Reconnecting

        /// How long the connection may be quiet before a `ping` is sent on it, or
        /// `nil` for none: a connection whose network went says nothing, and looks
        /// open until something is asked of it.
        var heartbeat: Duration?

        /// How long a `ping` may go unanswered before the connection is given up:
        /// longer than the agent takes for a `create` it answers first, as it answers
        /// one request at a time.
        var pingAnswer: Duration

        /// How long an answer may take at the longest while other things arrive over what the
        /// connection rides (`AgentConnecting.heard`): it comes behind them.
        var longestAnswer: Duration

        /// How long a connection has to stay before it counts as a good one, which
        /// lets the next one that ends be tried again at once (`stayedConnected`).
        var healthy: Duration

        /// The times of this Mac's agent, on its socket, unless another is said.
        public init(
            pause: Duration = .milliseconds(500),
            tries: Int = 30,
            answer: Duration = .seconds(30),
            reconnects: Reconnecting = .always,
            heartbeat: Duration? = nil,
            pingAnswer: Duration = .seconds(10),
            longestAnswer: Duration = .seconds(60),
            healthy: Duration = .seconds(60)
        ) {
            self.pause = pause
            self.tries = tries
            self.answer = answer
            self.reconnects = reconnects
            self.heartbeat = heartbeat
            self.pingAnswer = pingAnswer
            self.longestAnswer = longestAnswer
            self.healthy = healthy
        }

        /// What another machine's agent is tried with: once, with a heartbeat. Whether
        /// and when it is tried again is the window's (`CatalogRetry`).
        public static let remoteMachine = Times(tries: 1, reconnects: .never, heartbeat: .seconds(5))

        /// How long a connection whose network went can look open before the handler
        /// gives it up: the quiet before its `ping` and the wait for the answer. `nil`
        /// without a heartbeat, as nothing finds such a connection out.
        public var silenceUntilGivenUp: Duration? {
            heartbeat.map { $0 + pingAnswer }
        }
    }

    /// When a connection that ended is made again by the handler itself.
    public nonisolated enum Reconnecting: Equatable, Sendable {
        /// Whatever ended it, a limited number of tries in a row: this Mac's agent,
        /// on its socket, which a hand-over takes away for a while.
        case always

        /// Never: its end is reported at once, with why, and the window decides when
        /// to try again (`CatalogRetry`). Another Mac's, whose connection lasts as
        /// long as `ssh`'s.
        case never
    }
}
