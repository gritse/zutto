//
//  DaemonStarterManyAtOnceTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Many sessions asked for at once: no more than a few asked of the daemon at a time,
/// and none of a daemon that went meanwhile.
@MainActor
struct DaemonStarterManyAtOnceTests: DaemonStarterTesting {
    let jobs = FakeDaemonJobs()
    let daemon = FakeSessionDaemon()
    let ourselves = FakeSessionStarter()
    let said = DaemonStandingsSaid()

    /// Starts that are held back, each until the test lets its socket go.
    @MainActor
    private final class Held {
        private(set) var inFlight = 0
        private(set) var most = 0
        private(set) var entered: [String] = []
        private var waiting: [String: CheckedContinuation<Void, Never>] = [:]

        func hold(_ socket: String) async {
            inFlight += 1
            most = max(most, inFlight)
            entered.append(socket)

            await withCheckedContinuation { waiting[socket] = $0 }

            inFlight -= 1
        }

        func letGo(_ socket: String) {
            waiting.removeValue(forKey: socket)?.resume()
        }

        func letAllGo() {
            for socket in Array(waiting.keys) {
                letGo(socket)
            }
        }
    }

    @Test func neverMoreThanFourSessionsAreAskedOfTheDaemonAtOnce() async throws {
        let made = make()
        let held = Held()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.whileStarting = held.hold

        let starts = (1...10).map { number in
            Task {
                try await made.starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil(timeout: .seconds(60)) { held.inFlight == DaemonSessionStarter.startsAtOnce }

        // Nothing more is asked while four are on their way.
        try await Task.sleep(for: .milliseconds(100))

        #expect(held.inFlight == 4)
        #expect(count(.hello) == 1)

        // Each that is let go makes room for the next.
        while held.entered.count < 10 || held.inFlight > 0 {
            held.letAllGo()

            try await Task.sleep(for: .milliseconds(5))
        }

        for start in starts {
            try await start.value
        }

        #expect(held.most == 4)
        #expect(held.entered.count == 10)
        #expect(ourselves.started.isEmpty)
    }

    /// The daemon goes under a start while others wait for their turn: those do
    /// not ask a daemon that is known to be gone, each to find that out for
    /// itself. All of them wait for the one look into it, and when the daemon is
    /// back, it starts every one of them.
    @Test func startsThatWaitedForTheirTurnDoNotAskADaemonThatWentMeanwhile() async throws {
        let made = make()
        let held = Held()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "the daemon is gone"))]
        daemon.whileStarting = held.hold

        let starts = (1...6).map { number in
            Task {
                try await made.starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil(timeout: .seconds(60)) { held.inFlight == DaemonSessionStarter.startsAtOnce }

        let lost = try #require(held.entered.first)

        #expect(self.starts.count == 4)

        // The first one's daemon is gone. It is looked into once, for all three
        // that have no session yet, and then asked again as places come free:
        // three are still held, so one more is asked for now.
        held.letGo(lost)

        await waitUntil(timeout: .seconds(60)) { held.entered.count == 5 }

        #expect(count(.hello) == 2)
        #expect(held.inFlight == 4)
        #expect(ourselves.started.isEmpty)

        while held.entered.count < 7 || held.inFlight > 0 {
            held.letAllGo()

            try await Task.sleep(for: .milliseconds(5))
        }

        for start in starts {
            try await start.value
        }

        #expect(self.starts.count == 7)
        #expect(self.starts.filter { $0 == .start(socket: lost) }.count == 2)
        #expect(count(.hello) == 2)
        #expect(ourselves.started.isEmpty)
        #expect(held.most == 4)
        #expect(said.standings == [.daemon, .unknown, .daemon])
    }

    /// And when the daemon stays gone, they are started by the app, after the one
    /// look into it.
    @Test func startsThatWaitedForADaemonThatStaysGoneAreStartedByTheApp() async throws {
        let made = make(settle: Self.short)
        let held = Held()

        jobs.loaded = [Self.label]
        daemon.hellos = [.success(Self.same)]
        daemon.startResults = [.failure(.notReached(reason: "the daemon is gone"))]
        daemon.whileStarting = held.hold

        let starts = (1...6).map { number in
            Task {
                try await made.starter.start(socket: "/t/\(number)")
            }
        }

        await waitUntil(timeout: .seconds(60)) { held.inFlight == DaemonSessionStarter.startsAtOnce }

        let lost = try #require(held.entered.first)

        daemon.hellos = []
        held.letGo(lost)

        await waitUntil(timeout: .seconds(60)) { ourselves.started.count == 3 }

        #expect(self.starts.count == 4)
        #expect(jobs.calls == [.kickstart(Self.label), .bootout(Self.label), .install(Self.label)])
        #expect(Set(ourselves.started).count == 3)
        #expect(ourselves.started.contains(lost))

        held.letAllGo()

        for start in starts {
            try await start.value
        }

        #expect(self.starts.count == 4)
        #expect(ourselves.started.count == 3)
    }
}
