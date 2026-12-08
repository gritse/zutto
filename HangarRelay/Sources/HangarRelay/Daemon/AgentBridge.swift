//
//  AgentBridge.swift
//  Hangar
//

import Foundation

/// `hangar-session connect` through the stable link (`StableLink`): passing bytes
/// between the standard input and output and the agent's socket, both ways, as they
/// are. It knows nothing of the catalog's lines.
///
/// ```
/// Hangar on another Mac ── ssh ── stdin ──► hangar-session connect ──► agent's socket ──► agent
///                                ◄─ stdout ──                       ◄──
/// ```
///
/// While nobody listens on the socket and somebody holds the catalog's lock, the agent
/// is handing the catalog over, or starting: it tries again for a while, without
/// reading anything, so that the client's `hello` waits in the pipe and reaches the
/// agent at once, within the agent's time for it.
///
/// | Status | Meaning |
/// |---|---|
/// | 0 | The client's input ended, and the agent then ended the connection |
/// | 64 `EX_USAGE` | Started by hand with a terminal on its streams |
/// | 69 `EX_UNAVAILABLE` | No agent: nobody listens and nobody holds the lock |
/// | 71 `EX_OSERR` | Something is there that cannot be connected to |
/// | 75 `EX_TEMPFAIL` | The lock is held and nobody listened all the while |
/// | 76 `EX_PROTOCOL` | The agent ended the connection first, as after `retiring`: connect again |
/// | 77 `EX_NOPERM` | What listens there is another user's |
public nonisolated enum AgentBridge {
    /// How long it tries, and how often.
    public struct Times: Sendable {
        /// How long it tries while the lock is held: a hand-over's own limits, the
        /// answers under way and the holders being ended, are 10 seconds each.
        public var handover: Duration = .seconds(30)

        /// How long it tries while nobody holds the lock either: the moment between
        /// an agent that lets it go and one that takes it.
        public var grace: Duration = .seconds(1)

        /// The pause between two tries.
        public var pause: Duration = .milliseconds(100)

        public init(handover: Duration = .seconds(30), grace: Duration = .seconds(1), pause: Duration = .milliseconds(100)) {
            self.handover = handover
            self.grace = grace
            self.pause = pause
        }
    }

    /// No agent: nobody listens, and nobody holds the catalog's lock.
    public static let noAgent = EX_UNAVAILABLE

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
    /// - Returns: The status to exit with (see the table above).
    public static func connect(to socket: String, lock: String, name: String, times: Times = Times(), log: SessionLog) async -> Int32 {
        // Writing to a side that is gone must not end the program.
        signal(SIGPIPE, SIG_IGN)

        // The lines a person types are read off a terminal no better than frames,
        // and the terminal would keep the flag that has it not wait.
        guard isatty(STDIN_FILENO) == 0, isatty(STDOUT_FILENO) == 0 else {
            SessionProcess.say("usage: \(name) connect, with its input and output on pipes, as through ssh\n")

            return SessionExitStatus.usage
        }

        let descriptor: Int32

        switch await reach(socket, lock: lock, times: times) {
        case .connected(let connected):
            descriptor = connected

        case .failed(let status, let message):
            SessionProcess.say("\(name): \(message)\n")

            return status
        }

        // Asked before anything is passed on: nothing is said to a stranger.
        guard let peer = SessionSocket.peer(of: descriptor), peer.uid == getuid() else {
            close(descriptor)
            SessionProcess.say("\(name): what listens on \(socket) is not this user's agent, and is not connected to\n")

            return SessionExitStatus.notOurs
        }

        return await pass(descriptor, name: name, log: log)
    }

    /// The agent's connection, or why there is none.
    enum Reached {
        case connected(Int32)
        case failed(Int32, String)
    }

    /// Connects, trying again while the lock is held, or for a grace while not.
    static func reach(_ socket: String, lock: String, times: Times) async -> Reached {
        let clock = ContinuousClock()
        let start = clock.now

        while true {
            do throws(SessionSocketError) {
                return .connected(try SessionSocket.connect(to: socket))
            } catch .noSession {
                // Nobody listens: asked about below.
            } catch .noAnswer {
                // Listening and not taking connections now: tried again.
            } catch {
                return .failed(SessionExitStatus.systemFailure, error.message)
            }

            let waited = clock.now - start
            let held = isHeld(lock)

            guard waited < (held ? times.handover : times.grace) else {
                return held
                    ? .failed(SessionExitStatus.noAnswer, "Hangar Agent keeps the catalog and does not answer on \(socket): try again")
                    : .failed(noAgent, "Hangar Agent is not running: nobody listens on \(socket)")
            }

            try? await Task.sleep(for: times.pause)
        }
    }

    /// Whether an agent holds the catalog's lock. Asked with a shared lock taken and
    /// let go at once, which an agent that takes the lock in that moment takes for
    /// held, and tries again a moment later, as it does in a hand-over.
    static func isHeld(_ lock: String) -> Bool {
        let file = open(lock, O_RDONLY | O_CLOEXEC)

        guard file >= 0 else {
            return false
        }

        defer {
            close(file)
        }

        guard flock(file, LOCK_SH | LOCK_NB) == 0 else {
            return errno == EWOULDBLOCK
        }

        flock(file, LOCK_UN)

        return false
    }
}
