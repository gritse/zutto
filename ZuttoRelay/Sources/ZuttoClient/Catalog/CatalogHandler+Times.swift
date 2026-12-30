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

        /// How the connection is looked at after this Mac slept, and when its machine's
        /// tabs are told that it may be dead, or `nil` for a handler that does
        /// neither: a wake then only has the next `ping` sent, as this Mac's agent
        /// needs no more and an app says that runs no longer than it is looked at.
        ///
        /// An app that hands one in has more to do, or a part of it goes nowhere:
        ///
        /// - Its channel to an agent hands on when the machine was reached
        ///   (`AgentConnecting.connect(onReached:)`) and what is given up as dead
        ///   (`giveUpAsDead`), and ends such a connection without waiting for its
        ///   program's word (`RemoteAgentChannel`'s `endsAtOnceWhenGivenUp`).
        /// - Its way to a machine replaces a connection that is dead, and says which one
        ///   there is (`MachineConnection.replace`, `number`).
        /// - Its state tells the machine's tabs of `CatalogChanges.suspected` and
        ///   `wasThere`, and carries out `SessionAttachmentEffect.takeTyping`.
        /// - `CatalogState.quickTriesAfterWake`, for a network that comes back late.
        var wakeCheck: WakeCheck?

        /// The times of this Mac's agent, on its socket, unless another is said.
        public init(
            pause: Duration = .milliseconds(500),
            tries: Int = 30,
            answer: Duration = .seconds(30),
            reconnects: Reconnecting = .always,
            heartbeat: Duration? = nil,
            pingAnswer: Duration = .seconds(10),
            longestAnswer: Duration = .seconds(60),
            healthy: Duration = .seconds(60),
            wakeCheck: WakeCheck? = nil
        ) {
            self.pause = pause
            self.tries = tries
            self.answer = answer
            self.reconnects = reconnects
            self.heartbeat = heartbeat
            self.pingAnswer = pingAnswer
            self.longestAnswer = longestAnswer
            self.healthy = healthy
            self.wakeCheck = wakeCheck
        }

        /// What another machine's agent is tried with: once, with a heartbeat. Whether
        /// and when it is tried again is the window's (`CatalogRetry`).
        public static let remoteMachine = Times(tries: 1, reconnects: .never, heartbeat: .seconds(5))

        /// What the agent of a machine in the Mac's list is tried with: as any other
        /// machine's, and looked at after a sleep (`WakeCheck`), as the Mac's window
        /// outlives its Mac's sleep.
        public static let listedMachine = Times(tries: 1, reconnects: .never, heartbeat: .seconds(5), wakeCheck: WakeCheck())

        /// How long a connection whose network went can look open before the handler
        /// gives it up: the quiet before its `ping` and the wait for the answer. `nil`
        /// without a heartbeat, as nothing finds such a connection out.
        public var silenceUntilGivenUp: Duration? {
            heartbeat.map { $0 + pingAnswer }
        }
    }

    /// How a connection is looked at after this Mac slept: a `ping` goes out at once, and
    /// every line that comes says that the connection is there. The system says nothing
    /// of a connection that did not survive the sleep, and lets it look open for a
    /// quarter of a minute.
    public nonisolated struct WakeCheck: Equatable, Sendable {
        /// How long nothing may come before the connection is suspected to be dead, which
        /// has its machine's tabs wait: longer than an answer takes on a line that is
        /// there. A suspicion can be unfounded, and is then taken back.
        var suspicion: Duration

        /// How long nothing may come before the connection is given up as dead. One that
        /// survived the sleep is taken for dead too when its network is back late: TCP
        /// sends again after pauses that grow, and past about two seconds the next one
        /// comes after this time. It is made anew then, about when it would have
        /// answered, and a longer time would keep every dead one waiting for longer.
        var answer: Duration

        /// How much longer than it was to take a wait has to have taken for this Mac to
        /// have slept, or the app to have stood still: what was on its way meanwhile
        /// had no chance to come.
        var oversleep: Duration

        /// How long a machine's agent has to answer over a connection that was made
        /// anew, before its tabs, which attach once it answered, attach without it: an
        /// agent that hangs keeps no session from them.
        var agentAnswer: Duration

        public init(
            suspicion: Duration = .seconds(1),
            answer: Duration = .seconds(3),
            oversleep: Duration = .seconds(2),
            agentAnswer: Duration = .seconds(3)
        ) {
            self.suspicion = suspicion
            self.answer = answer
            self.oversleep = oversleep
            self.agentAnswer = agentAnswer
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
