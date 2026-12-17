//
//  AgentBridge+Reaching.swift
//  Zutto
//

import Foundation

// Reaching the agent's socket: at once when it listens; while nobody listens and the
// lock is held, as in a hand-over, again and again for a while; once the lock is free,
// for a moment from when it was last seen held, then "no agent".

extension AgentBridge {
    /// The agent's connection, or why there is none.
    enum Reached {
        case connected(Int32)
        case failed(Int32, String)
    }

    /// What one try came to.
    private enum Try {
        case reached(Reached)
        case nobody
    }

    /// Connects, trying again while the lock is held, or for a grace once not.
    ///
    /// - Parameters:
    ///   - agent: What the agent is called in what is said of it (`AgentBridge.connect`).
    ///   - peer: Who is at the other end of a connection: a test says.
    static func reach(
        _ socket: String,
        lock: String,
        agent: String = AgentBridge.zuttoAgent,
        times: Times,
        peer: (Int32) -> SessionPeer? = SessionSocket.peer(of:)
    ) async -> Reached {
        let clock = ContinuousClock()
        let start = clock.now
        var freeSince: ContinuousClock.Instant?

        while true {
            if case .reached(let reached) = attempt(socket, peer: peer) {
                return reached
            }

            let now = clock.now

            if isHeld(lock) {
                freeSince = nil

                guard now - start < times.handover else {
                    return .failed(SessionExitStatus.noAnswer, "\(agent) keeps the catalog and does not answer on \(socket): try again")
                }
            } else {
                let since = freeSince ?? now

                freeSince = since

                guard now - since < times.grace else {
                    return .failed(noAgent, "\(agent) is not running: nobody listens on \(socket)")
                }
            }

            try? await Task.sleep(for: times.pause)
        }
    }

    /// Connects once. Nobody there, also one that took the connection and is gone
    /// before it could be asked who it is, is tried again.
    private static func attempt(_ socket: String, peer: (Int32) -> SessionPeer?) -> Try {
        let descriptor: Int32

        do throws(SessionSocketError) {
            descriptor = try SessionSocket.connect(to: socket)
        } catch .noSession, .noAnswer {
            return .nobody
        } catch {
            return .reached(.failed(SessionExitStatus.systemFailure, error.message))
        }

        // Asked before anything is passed on: nothing is said to a stranger.
        guard let peer = peer(descriptor) else {
            close(descriptor)

            return .nobody
        }

        guard peer.uid == getuid() else {
            close(descriptor)

            return .reached(.failed(SessionExitStatus.notOurs, "what listens on \(socket) is not this user's agent, and is not connected to"))
        }

        return .reached(.connected(descriptor))
    }

    /// Whether an agent holds the catalog's lock. Asked with a shared lock taken and
    /// let go at once; an agent that tries to take the lock in that moment tries
    /// again a few milliseconds later.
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
