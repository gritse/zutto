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
        case restart
    }

    private(set) var calls: [Call] = []

    /// What `hello` answers, one after the other; the last one is kept for every
    /// question after it. Empty means that no daemon is reached.
    var hellos: [Result<DaemonHello, DaemonAskError>] = []

    /// What `start` comes to. Without one, a session of process 1000 and up.
    var startResults: [Result<pid_t, DaemonAskError>] = []

    /// What `restart` fails with, if it does.
    var restartError: DaemonAskError?

    /// Called when the daemon was told to restart: a test says here what answers
    /// from then on.
    var whenRestarted: (() -> Void)?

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

    func restart() async throws(DaemonAskError) {
        calls.append(.restart)

        if let restartError {
            throw restartError
        }

        whenRestarted?()
    }
}
