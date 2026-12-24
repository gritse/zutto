//
//  AgentBridge.swift
//  Zutto
//

import Foundation

/// `zutto-session connect` through the stable link (`StableLink`): passing bytes
/// between the standard input and output and the agent's socket, both ways, as they
/// are. It knows nothing of the catalog's lines.
///
/// ```
/// Zutto on another Mac ── ssh ── stdin ──► zutto-session connect ──► agent's socket ──► agent
///                                ◄─ stdout ──                       ◄──
/// ```
///
/// While nobody listens on the socket and somebody holds the catalog's lock, the agent
/// is handing the catalog over, or starting: it tries again for a while, without
/// reading anything, so that the client's `hello` waits in the pipe and reaches the
/// agent at once (`AgentBridge+Reaching`).
///
/// | Status | Meaning |
/// |---|---|
/// | 0 | The client's input ended, and the agent then ended the connection, or did not within a while |
/// | 64 `EX_USAGE` | Started by hand with a terminal on its streams |
/// | 69 `EX_UNAVAILABLE` | No agent: nobody listens, and nobody held the lock for a second, also a daemon that runs but could not open its catalog |
/// | 71 `EX_OSERR` | Something is there that cannot be connected to, or the program's descriptors could not be set up |
/// | 75 `EX_TEMPFAIL` | The lock is held and nobody listened all the while |
/// | 76 `EX_PROTOCOL` | The agent ended the connection first, for whatever reason: `retiring`, its end, a `hello` too late or refused, a reader too slow. The client reads the last line before the end, and connects again a limited number of times |
/// | 77 `EX_NOPERM` | What listens there is another user's |
public nonisolated enum AgentBridge {
    /// How long it tries, and how often.
    public struct Times: Sendable {
        /// How long it tries while the lock is held: a hand-over's own limits, the
        /// answers under way and the holders being ended, are 10 seconds each.
        public var handover: Duration

        /// How long it tries once nobody holds the lock either, from when it was
        /// last seen held: the moment between an agent that lets it go and one that
        /// takes it.
        public var grace: Duration

        /// The pause between two tries.
        public var pause: Duration

        /// How long the agent has to end the connection after the client's input
        /// ended.
        public var afterInput: Duration

        public init(
            handover: Duration = .seconds(30),
            grace: Duration = .seconds(1),
            pause: Duration = .milliseconds(100),
            afterInput: Duration = .seconds(30)
        ) {
            self.handover = handover
            self.grace = grace
            self.pause = pause
            self.afterInput = afterInput
        }
    }

    /// No agent: nobody listens, and nobody holds the catalog's lock.
    public static let noAgent = EX_UNAVAILABLE

    /// What a Mac's agent is called in what `connect` says of it.
    public static let zuttoAgent = "Zutto Agent"

    /// What the agent of a Linux machine is called in what `zutto-session connect`
    /// says of it, after its own name: the program's agent.
    public static let itsAgent = AgentStartWords.itsAgent

    /// The agent ended the connection before the client did.
    public static let endedByTheAgent = CatalogReply.handingOverStatus

    /// Connects to the agent's socket, trying again while the lock is held, and
    /// passes bytes between it and the standard input and output until either side
    /// ends.
    ///
    /// - Parameters:
    ///   - socket: The agent's socket (`AgentSocket`).
    ///   - lock: The catalog's lock (`CatalogPlace.lock`).
    ///   - name: What the program calls itself in what it prints.
    ///   - agent: What it calls the agent in what it prints: Zutto Agent on a Mac,
    ///     its agent on Linux.
    /// - Returns: The status to exit with (see the table above).
    public static func connect(
        to socket: String,
        lock: String,
        name: String,
        agent: String = zuttoAgent,
        times: Times = Times(),
        log: SessionLog
    ) async -> Int32 {
        // Writing to a side that is gone must not end the program.
        signal(SIGPIPE, SIG_IGN)

        // The lines a person types are read off a terminal no better than frames,
        // and the terminal would keep the flag that has it not wait.
        guard isatty(STDIN_FILENO) == 0, isatty(STDOUT_FILENO) == 0 else {
            SessionProcess.say(usage(of: name))

            return SessionExitStatus.usage
        }

        let descriptor: Int32

        switch await reach(socket, lock: lock, agent: agent, times: times) {
        case .connected(let connected):
            descriptor = connected

        case .failed(let status, let message):
            SessionProcess.say("\(name): \(message)\n")

            return status
        }

        let streams: StandardStreams

        do {
            streams = try StandardStreams.take()
        } catch {
            close(descriptor)
            SessionProcess.say("\(name): \(error.message)\n")

            return SessionExitStatus.systemFailure
        }

        let input = SessionProcess.endedIfADevice(streams.input)

        return await pass(descriptor, input: input, output: streams.output, name: name, times: times, log: log)
    }

    /// How the program is started through the link, for a person who started it
    /// with a terminal on its streams.
    public static func usage(of name: String) -> String {
        """
        usage: \(name) connect
               \(name) attach <absolute path of a session's socket>
        with the input and output on pipes, as through ssh

        """
    }
}
