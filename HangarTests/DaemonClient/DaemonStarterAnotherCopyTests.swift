//
//  DaemonStarterAnotherCopyTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A daemon of another copy of the app, or of this one before it was moved: this copy's
/// agent registered in its place, once.
@MainActor
struct DaemonStarterAnotherCopyTests: DaemonStarterTesting {
    let agent = FakeLaunchAgent()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    /// Another copy of the app has the agent: after the restart, this copy's is
    /// registered in its place, once.
    @Test func daemonOfAnotherCopyIsReplacedByRegisteringThisCopysAgentOnce() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(daemon.calls.last == .start(socket: "/t/a"))
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonOfAnotherCopyThatStaysIsGivenUpAfterEveryRemedyWasTriedOnce() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.otherCopy)]

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.otherCopy)])
    }

    /// The app was moved, as from Downloads to Applications: its file is the same,
    /// so the daemon says it is this build, but it starts sessions from where the
    /// app was, where nothing is any more. It is another copy's all the same, and
    /// this copy's agent is registered in its place.
    @Test func daemonOfThisBuildWhoseProgramIsElsewhereIsReplacedLikeAnotherCopys() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.leftBehind)]

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// A daemon that cannot start its program at all, as one whose app was moved
    /// from under it, or that does not know what it is asked, is looked into again
    /// for that very session: it turns out to be another copy's, is replaced, and
    /// the new one starts the session.
    @Test(arguments: [SessionExitStatus.systemFailure, SessionExitStatus.usage])
    func daemonThatCouldNotEvenTryIsLookedIntoAgainAndReplacedForThatSession(status: Int32) async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.refused(status: status, message: "the session could not be started: No such file or directory"))]

        // What it says of itself once it is asked again: its program is elsewhere.
        daemon.whileStarting = { [daemon] _ in
            if daemon.calls.filter({ $0 == .start(socket: "/t/a") }).count == 1 {
                daemon.hellos = [.success(Self.leftBehind)]
            }
        }

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.unregister, .register])
        #expect(count(.restart) == 1)
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// And when it cannot be replaced either, the app starts that session.
    @Test func daemonThatCouldNotEvenTryTwiceLeavesTheSessionToTheApp() async throws {
        let made = make()
        let refusal = DaemonAskError.refused(status: SessionExitStatus.systemFailure, message: "the session could not be started: No such file or directory")

        agent.status = .enabled
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(refusal), .failure(refusal)]

        try await made.starter.start(socket: "/t/a")

        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown, .daemon, .unknown])
    }
}
