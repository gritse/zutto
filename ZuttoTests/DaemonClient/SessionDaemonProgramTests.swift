//
//  SessionDaemonProgramTests.swift
//  ZuttoTests
//

import AppKit
import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The real daemon as the app knows it: neither it nor a session is an application to
/// the system, asked in the app that hosts the tests, which is one, and run from a
/// copy of Zutto Agent that the app made (`DaemonCopy`), asked over its socket how
/// many sessions run from its copy, as the app asks before it takes a copy away. The
/// rest of the daemon's tests are Zutto Agent's.
@Suite(.serialized)
@MainActor
struct SessionDaemonProgramTests {
    private func isGone(_ pid: pid_t) async -> Bool {
        await waitUntil(timeout: .seconds(20)) { !SessionSandbox.isAlive(pid) }

        return !SessionSandbox.isAlive(pid)
    }

    /// Neither the daemon nor a session ever becomes an application to the system,
    /// though both are an app's program: one that did would show in the Dock and be
    /// taken for a running app. The app that hosts the tests is one, which shows
    /// that the question is answered here.
    @Test func neitherTheDaemonNorASessionIsAnApplicationToTheSystem() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startCatalogDaemon()
            let daemon = started.daemon
            let session = try await sandbox.startSession(with: started)

            // Both answered, so both are past where an application would be made.
            #expect(try await daemon.connection.hello().pid == daemon.pid)

            let descriptor = try sandbox.connect(to: session.socket)

            await waitUntil(timeout: .seconds(20)) { DescriptorPipes.bytesWaiting(on: descriptor) > 0 }

            close(descriptor)

            #expect(NSRunningApplication(processIdentifier: getpid()) != nil)
            #expect(NSRunningApplication(processIdentifier: daemon.pid) == nil)
            #expect(NSRunningApplication(processIdentifier: session.pid) == nil)
        }
    }

    /// A copy of Zutto Agent in a folder of the test's own, as the app makes one
    /// for its daemon: the sessions of its program are the test's alone, where
    /// other tests start sessions of the agent inside the app meanwhile.
    private func copyOfTheAgent(in folder: TemporaryFolder) async throws -> String {
        let agent = Bundle.main.bundlePath + "/" + DaemonProgram.bundleInApp
        let build = try #require(ProgramBuild(bundle: agent))
        let place = DaemonPlace(build: .tests, agent: build, agents: folder.url.path + "/Agents")

        try await DaemonCopy.make(place, from: agent, isInUse: { _ in false })

        return place.executable
    }

    /// The daemon says how many sessions run from its copy: what the app goes by
    /// before it takes an older copy away.
    @Test func sessionsAreTheOnesOfItsCopyThatStillRun() async throws {
        let folder = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startCatalogDaemon(program: try await copyOfTheAgent(in: folder))
            let daemon = started.daemon

            #expect(try await daemon.connection.sessions() == 0)

            let first = try await sandbox.startSession(with: started)
            _ = try await sandbox.startSession(with: started)

            #expect(try await daemon.connection.sessions() == 2)

            #expect(SessionSocket.endSession(at: first.socket) == first.pid)
            #expect(await isGone(first.pid))
            #expect(try await daemon.connection.sessions() == 1)
        }
    }

    /// A daemon that ended and was started again, as the system does after a
    /// crash, still counts the sessions the one before it started, which run on as
    /// nobody's children: an app must not take their copy away.
    @Test func daemonStartedAgainCountsTheSessionsOfTheOneBefore() async throws {
        let folder = try TemporaryFolder()

        try await SessionSandbox.run { sandbox in
            let program = try await copyOfTheAgent(in: folder)
            let started = try await sandbox.startCatalogDaemon(program: program)
            let first = started.daemon
            let session = try await sandbox.startSession(with: started)

            SystemByHand.kill(first.pid, SIGKILL)

            await waitUntil(timeout: .seconds(20)) { SessionSandbox.parent(of: session.pid) == 1 }

            #expect(SessionSandbox.parent(of: session.pid) == 1)

            let second = try await sandbox.startCatalogDaemon(program: program, folder: started.folder, catalog: started.catalog, socket: "d2").daemon

            #expect(try await second.connection.sessions() == 1)
        }
    }
}
