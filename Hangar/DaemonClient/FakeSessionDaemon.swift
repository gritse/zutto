//
//  FakeSessionDaemon.swift
//  Hangar
//

import Darwin
import HangarRelay

/// A daemon that answers what a test tells it to, and records what it was asked.
final class FakeSessionDaemon: SessionDaemonAsking {
    enum Call: Hashable {
        case hello
        case start(socket: String)
        case sessions
    }

    private(set) var calls: [Call] = []

    /// What `hello` answers, one after the other; the last one is kept for every
    /// question after it. Empty means that no daemon is reached.
    var hellos: [Result<DaemonHello, DaemonAskError>] = []

    /// What `start` comes to. Without one, a session of process 1000 and up.
    var startResults: [Result<pid_t, DaemonAskError>] = []

    /// What `sessions` answers. Without one, no daemon is reached.
    var sessionsResult: Result<Int, DaemonAskError>?

    /// What the agent's socket answers, the last again and again; none is no
    /// agent.
    var agentHellos: [Result<DaemonHello, DaemonAskError>] = []

    /// How often the agent's socket was asked: apart from `calls`, which are the
    /// daemon's own socket's.
    private(set) var agentHellosAsked = 0

    /// Called while a `start` is asked, with its socket, before it answers: a test
    /// holds a start back here, or counts how many are asked at once.
    var whileStarting: ((String) async -> Void)?

    /// Called while a `hello` is asked, before it answers: a test holds a question
    /// back here, or notes who asked it.
    var whileGreeting: (() async -> Void)?

    private var nextPid: pid_t = 1000

    func hello() async throws(DaemonAskError) -> DaemonHello {
        calls.append(.hello)

        await whileGreeting?()

        guard let next = hellos.first else {
            throw .notReached(reason: "no daemon")
        }

        if hellos.count > 1 {
            hellos.removeFirst()
        }

        return try next.get()
    }

    func start(socket: String) async throws(DaemonAskError) -> pid_t {
        calls.append(.start(socket: socket))

        await whileStarting?(socket)

        guard !startResults.isEmpty else {
            nextPid += 1

            return nextPid
        }

        return try startResults.removeFirst().get()
    }

    func agentHello() async throws(DaemonAskError) -> DaemonHello {
        agentHellosAsked += 1

        guard let next = agentHellos.first else {
            throw .notReached(reason: "no agent")
        }

        if agentHellos.count > 1 {
            agentHellos.removeFirst()
        }

        return try next.get()
    }

    func sessions() async throws(DaemonAskError) -> Int {
        calls.append(.sessions)

        guard let sessionsResult else {
            throw .notReached(reason: "no daemon")
        }

        return try sessionsResult.get()
    }
}
