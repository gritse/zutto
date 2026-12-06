//
//  DaemonStarterFailedStartTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// A start the daemon does not carry out: a daemon that is gone, that does not answer,
/// or whose session cannot listen.
@MainActor
struct DaemonStarterFailedStartTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    /// The daemon took the connection and did not answer: it may have started the
    /// session all the same, so nothing more is asked of it for this one, and the
    /// app starts it. Nothing is called trouble before the next session has looked.
    @Test func daemonThatDoesNotAnswerAStartHasThatSessionStartedByTheApp() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]

        try await made.starter.start(socket: "/t/a")

        #expect(daemon.calls == [.hello, .start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown])

        // The next one looks for the daemon again, and finds it.
        try await made.starter.start(socket: "/t/b")

        #expect(daemon.calls == [.hello, .start(socket: "/t/a"), .hello, .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// The daemon died a moment ago, and the app still took it for ready: the
    /// first session after that finds nobody listening. The system starts a daemon
    /// again within moments, so it is waited for, and it starts that session: one
    /// the app started would end with a Force Quit for as long as it lives.
    @Test func daemonThatDiedIsWaitedForAndStartsTheSessionThatFoundItGone() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        try await made.starter.start(socket: "/t/a")

        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        // launchd is at it: the daemon answers again after a moment.
        daemon.whileStarting = { [daemon] _ in
            if daemon.calls.filter({ $0 == .start(socket: "/t/b") }).count == 1 {
                daemon.hellos = [.failure(.notReached(reason: "Connection refused")), .failure(.notReached(reason: "Connection refused")), .success(Self.same)]
            }
        }

        try await made.starter.start(socket: "/t/b")

        #expect(jobs.calls.isEmpty)
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a"), .start(socket: "/t/b"), .start(socket: "/t/b")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon, .unknown, .daemon])
    }

    /// The daemon that answered ended, maybe a moment after the system started it,
    /// and the system starts it again no sooner than its hold is over: until then
    /// it is waited for, also far beyond the time a daemon has to answer, and
    /// nothing is done to it. Having it started by hand would only make it later.
    @Test func daemonThatDiedYoungIsWaitedForThroughTheSystemsHoldAndNothingIsDoneToIt() async throws {
        let made = make(settle: Self.short, systemHold: .seconds(60))

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        // Thirty questions take six times as long as a daemon has to answer: it
        // comes back within the hold, but not within that time.
        daemon.whileStarting = { [daemon] _ in
            if daemon.calls.filter({ $0 == .start(socket: "/t/a") }).count == 1 {
                daemon.hellos = Array(repeating: .failure(.notReached(reason: "Connection refused")), count: 30) + [.success(Self.reborn)]
            }
        }

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls.isEmpty)
        #expect(count(.hello) == 32)
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/a")])
        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// A daemon that took the connection and did not answer is not gone: the
    /// system starts nothing in its place, and the next session waits no hold for
    /// it before it has the system start it again.
    @Test func daemonThatDidNotAnswerAStartIsNotWaitedForThroughAHold() async throws {
        let made = make(settle: Self.short, systemHold: .seconds(60))

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]

        try await made.starter.start(socket: "/t/a")

        // It would answer in time for a session that waited through a hold.
        daemon.hellos = Array(repeating: .failure(.noAnswer), count: 30) + [.success(Self.same)]

        jobs.whenStarted = { [daemon] _ in
            daemon.hellos = [.success(Self.same)]
        }

        try await made.starter.start(socket: "/t/b")

        #expect(jobs.calls == [.kickstart(Self.label)])
        #expect(starts == [.start(socket: "/t/a"), .start(socket: "/t/b")])
        #expect(ourselves.started == ["/t/a"])
    }

    /// A daemon that was found gone long ago, and that nobody looked into then, is
    /// not on its way back any more: with every remedy tried, the next session is
    /// started by the app after one question, and nobody waits for the daemon.
    @Test func daemonFoundGoneLongAgoIsNotWaitedForAgain() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])

        made.readiness.daemonWentMissing(isGone: true)

        // Long against the time the daemon has to answer.
        try await Task.sleep(for: .milliseconds(500))

        let hellosBefore = count(.hello)

        try await made.starter.start(socket: "/t/b")

        #expect(count(.hello) == hellosBefore + 1)
        #expect(ourselves.started == ["/t/a", "/t/b"])
    }

    /// Every remedy was tried earlier in the life of the app, and the daemon came
    /// back since: when it is found gone again, it is waited for all the same, and
    /// starts the session.
    @Test func daemonThatDiedAfterEveryRemedyWasTriedIsWaitedForAllTheSame() async throws {
        let made = make(settle: Self.short, systemHold: .seconds(60))

        jobs.loaded = [Self.label]

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(ourselves.started == ["/t/a"])

        daemon.hellos = [.success(Self.same)]

        try await made.starter.start(socket: "/t/b")

        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        daemon.whileStarting = { [daemon] socket in
            if socket == "/t/c", daemon.calls.filter({ $0 == .start(socket: "/t/c") }).count == 1 {
                daemon.hellos = Array(repeating: .failure(.notReached(reason: "Connection refused")), count: 30) + [.success(Self.reborn)]
            }
        }

        try await made.starter.start(socket: "/t/c")

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(starts == [.start(socket: "/t/b"), .start(socket: "/t/c"), .start(socket: "/t/c")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.app(.noAnswer), .daemon, .unknown, .daemon])
    }

    /// A daemon that stays gone through its wait and every remedy leaves the
    /// session to the app after all.
    @Test func daemonThatDiedAndStaysGoneLeavesTheSessionToTheApp() async throws {
        let made = make(settle: Self.short)

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "Connection refused"))]

        daemon.whileStarting = { [daemon] _ in
            daemon.hellos = []
        }

        try await made.starter.start(socket: "/t/a")

        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(starts == [.start(socket: "/t/a")])
        #expect(ourselves.started == ["/t/a"])
        #expect(said.standings == [.daemon, .unknown, .app(.noAnswer)])
    }

    /// The session's program ran and could not listen: it would fail the same way
    /// for the app, so the tab is told.
    @Test func sessionTheDaemonCouldNotStartIsNotStartedAnotherWay() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.refused(status: SessionExitStatus.noAnswer, message: "the session did not listen in time"))]

        await #expect(throws: SessionLaunchError.startFailed(status: SessionExitStatus.noAnswer, message: "the session did not listen in time")) {
            try await made.starter.start(socket: "/t/a")
        }

        #expect(ourselves.started.isEmpty)
        #expect(said.standings == [.daemon])
    }

    /// A daemon that did not answer in time may have started the session all the
    /// same: the app's own start then finds one listening, which is the one.
    @Test func sessionThatListensAfterAllIsTheOneThatWasAskedFor() async throws {
        let made = make()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.noAnswer)]
        ourselves.failure = .startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")

        try await made.starter.start(socket: "/t/a")

        #expect(ourselves.started == ["/t/a"])
    }

    @Test func sessionTheAppCannotStartItselfIsToldAsItFailed() async throws {
        let made = make()

        jobs.installError = .launchctl(reason: "launchctl bootstrap ended with status 5")
        ourselves.failure = .startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")

        await #expect(throws: SessionLaunchError.startFailed(status: SessionExitStatus.listensAlready, message: "a session listens there already")) {
            try await made.starter.start(socket: "/t/a")
        }
    }
}
