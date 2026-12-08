//
//  AgentBridgeReachingTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// How `connect` reaches the agent's socket: at once when it listens; with nobody
/// there, "no agent" (69) after a short grace when nobody holds the catalog's lock, and
/// "try again" (75) after trying all the while when somebody does, as in a hand-over.
struct AgentBridgeReachingTests {
    private static let quick = AgentBridge.Times(handover: .milliseconds(500), grace: .milliseconds(100), pause: .milliseconds(20))

    @Test func nobodyListeningAndNoLockIsNoAgent() async throws {
        let folder = try TemporaryFolder.short()

        guard case .failed(let status, let message) = await AgentBridge.reach(folder.url.path + "/agent", lock: folder.url.path + "/lock", times: Self.quick) else {
            Issue.record("connected to nothing")

            return
        }

        #expect(status == AgentBridge.noAgent)
        #expect(message.contains("not running"))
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
}
