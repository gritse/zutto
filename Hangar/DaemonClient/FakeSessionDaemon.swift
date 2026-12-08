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
        case sessions
    }

    private(set) var calls: [Call] = []

    /// What `hello` answers, one after the other; the last one is kept for every
    /// question after it. Empty means that no daemon is reached.
    var hellos: [Result<DaemonHello, DaemonAskError>] = []

    /// What `sessions` answers. Without one, no daemon is reached.
    var sessionsResult: Result<Int, DaemonAskError>?

    /// Called while a `hello` is asked, before it answers: a test holds a question
    /// back here, or notes who asked it.
    var whileGreeting: (() async -> Void)?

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

    func sessions() async throws(DaemonAskError) -> Int {
        calls.append(.sessions)

        guard let sessionsResult else {
            throw .notReached(reason: "no daemon")
        }

        return try sessionsResult.get()
    }
}
