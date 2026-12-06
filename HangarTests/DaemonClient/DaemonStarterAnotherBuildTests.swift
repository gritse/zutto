//
//  DaemonStarterAnotherBuildTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A daemon of another build, as an update leaves it: asked to start again, once, and
/// the system left to start it.
@MainActor
struct DaemonStarterAnotherBuildTests: DaemonStarterTesting {
    let agent = FakeLaunchAgent()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    /// An update of the app left the old daemon running: it is asked to start
    /// again, and the new one is used.
    @Test func daemonOfAnotherBuildIsAskedToStartAgainAndTheNewOneIsUsed() async throws {
        let made = make()

        agent.status = .enabled
        daemon.hellos = [.success(Self.older), .success(Self.same)]

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls == [.hello, .restart, .hello, .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    @Test func daemonThatStaysAnotherBuildIsAskedToStartAgainOnlyOnce() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(count(.restart) == 1)
        // Its program is at this app's path: registering again would change nothing.
        #expect(agent.calls.isEmpty)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings == [.app(.otherBuild)])
    }

    /// A daemon that ran for less than ten seconds is held back by the system
    /// after it exits. Having the system start it by hand then makes it later
    /// still: the app starts that session itself, keeps the remedy, and says
    /// nothing is wrong, because nothing is.
    @Test func daemonThatIsSlowToComeBackAfterARestartIsNotStartedByHandAndNotCalledTrouble() async throws {
        let made = make(settle: Self.short)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        daemon.whenRestarted = { [daemon] in
            daemon.hellos = []
        }

        try await made.starter.start(socket: "/t/a")
        try await made.starter.start(socket: "/t/b")

        #expect(agent.calls.isEmpty)
        #expect(count(.restart) == 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
        #expect(said.standings.isEmpty)

        // The system has started it meanwhile: the next session finds it.
        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/c")

        #expect(agent.calls.isEmpty)
        #expect(daemon.calls.last == .start(socket: "/t/c"))
        #expect(said.standings == [.daemon])
    }

    /// Once the system had its time and the daemon still does not answer, it is
    /// started by hand as any daemon that does not answer.
    @Test func daemonThatNeverCameBackAfterARestartIsStartedByHandLater() async throws {
        let made = make(settle: Self.short, restartHold: .zero)

        agent.status = .enabled
        daemon.hellos = [.success(Self.older)]

        daemon.whenRestarted = { [daemon] in
            daemon.hellos = []
        }

        agent.whenStarted = { [daemon] in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/a")

        #expect(agent.calls == [.kickstart])
        #expect(count(.restart) == 1)
        #expect(daemon.calls.last == .start(socket: "/t/a"))
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }
}
