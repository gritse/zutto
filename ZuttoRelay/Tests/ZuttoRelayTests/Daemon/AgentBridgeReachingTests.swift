//
//  AgentBridgeReachingTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// How `connect` reaches the agent's socket: at once when it listens; with nobody
/// there, "no agent" (69) after a short grace when nobody holds the catalog's lock, and
/// "try again" (75) after trying all the while when somebody does, as in a hand-over;
/// the grace counts from when the lock was last seen held; a connection whose peer
/// cannot be told is nobody, tried again, and another user's is refused (77).
struct AgentBridgeReachingTests {
    private static let quick = AgentBridge.Times(handover: .milliseconds(500), grace: .milliseconds(100), pause: .milliseconds(20))

    @Test func nobodyListeningAndNoLockIsNoAgent() async throws {
        let folder = try TemporaryFolder.short()

        guard case .failed(let status, let message) = await AgentBridge.reach(folder.url.path + "/agent", lock: folder.url.path + "/lock", times: Self.quick) else {
            Issue.record("connected to nothing")

            return
        }

        #expect(status == AgentBridge.noAgent)
        #expect(message.hasPrefix("Zutto Agent is not running"))
    }

    /// A Linux machine's `zutto-session` calls the agent its own.
    @Test func agentIsCalledAsItsProgramSays() async throws {
        let folder = try TemporaryFolder.short()

        guard case .failed(_, let message) = await AgentBridge.reach(folder.url.path + "/agent", lock: folder.url.path + "/lock", agent: AgentBridge.itsAgent, times: Self.quick) else {
            Issue.record("connected to nothing")

            return
        }

        #expect(message.hasPrefix("its agent is not running: nobody listens on "))
    }

    @Test func nobodyListeningWhileTheLockIsHeldIsTriedAgainThenTryAgain() async throws {
        let folder = try TemporaryFolder.short()
        let lock = folder.url.path + "/lock"
        let held = open(lock, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)

        defer {
            close(held)
        }

        #expect(flock(held, LOCK_EX | LOCK_NB) == 0)
        #expect(AgentBridge.isHeld(lock))

        let started = ContinuousClock.now

        guard case .failed(let status, _) = await AgentBridge.reach(folder.url.path + "/agent", lock: lock, times: Self.quick) else {
            Issue.record("connected to nothing")

            return
        }

        #expect(status == SessionExitStatus.noAnswer)
        #expect(ContinuousClock.now - started >= .milliseconds(500))
    }

    @Test func lockNobodyHoldsIsNotHeld() throws {
        let folder = try TemporaryFolder.short()
        let lock = folder.url.path + "/lock"

        #expect(!AgentBridge.isHeld(lock))

        _ = FileManager.default.createFile(atPath: lock, contents: nil)

        #expect(!AgentBridge.isHeld(lock))
    }

    /// The lock was held longer than the grace and then let go: a listener that comes
    /// within the grace after that is reached.
    @Test func graceCountsFromWhenTheLockWasLastSeenHeld() async throws {
        let folder = try TemporaryFolder.short()
        let socket = folder.url.path + "/agent"
        let lock = folder.url.path + "/lock"
        let held = open(lock, O_RDWR | O_CREAT | O_CLOEXEC, 0o600)

        try #require(flock(held, LOCK_EX | LOCK_NB) == 0)

        let times = AgentBridge.Times(handover: .seconds(30), grace: .seconds(1), pause: .milliseconds(20))
        let reaching = Task {
            await AgentBridge.reach(socket, lock: lock, times: times)
        }

        // A test of the grace itself: the lock is held for longer than it.
        try await Task.sleep(for: .milliseconds(1500))

        close(held)

        let listener = try SessionListener(path: socket)

        defer {
            listener.close()
        }

        guard case .connected(let descriptor) = await reaching.value else {
            Issue.record("not connected")

            return
        }

        close(descriptor)
    }

    /// The other end gone before it could be asked who it is: tried again.
    @Test func peerThatCannotBeToldIsTriedAgain() async throws {
        let folder = try TemporaryFolder.short()
        let socket = folder.url.path + "/agent"
        let listener = try SessionListener(path: socket)
        var asked = 0

        defer {
            listener.close()
        }

        // The grace is not what this is about: long, for a busy run.
        let times = AgentBridge.Times(grace: .seconds(30), pause: .milliseconds(20))
        let reached = await AgentBridge.reach(socket, lock: folder.url.path + "/lock", times: times) { _ in
            asked += 1

            return asked < 3 ? nil : SessionPeer(pid: 1, uid: getuid())
        }

        guard case .connected(let descriptor) = reached else {
            Issue.record("not connected")

            return
        }

        close(descriptor)

        #expect(asked == 3)
    }

    @Test func anotherUsersAgentIsRefused() async throws {
        let folder = try TemporaryFolder.short()
        let socket = folder.url.path + "/agent"
        let listener = try SessionListener(path: socket)

        defer {
            listener.close()
        }

        let reached = await AgentBridge.reach(socket, lock: folder.url.path + "/lock", times: Self.quick) { _ in
            SessionPeer(pid: 1, uid: getuid() + 1)
        }

        guard case .failed(let status, let message) = reached else {
            Issue.record("connected to another user's")

            return
        }

        #expect(status == SessionExitStatus.notOurs)
        #expect(message.contains("not this user's agent"))
    }
}
