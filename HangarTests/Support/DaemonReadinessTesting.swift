//
//  DaemonReadinessTesting.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay

/// What the tests of what finds out whether the daemon that keeps this Mac's catalog
/// can be used share: fake copies and launch agents, a fake daemon, the daemons'
/// answers, and the readiness made of them. The tests are about when the agent is
/// installed, what is done about a daemon that does not answer, each once, what only
/// looking may do, and what is said about it (`DaemonReadiness…Tests`).
///
/// How long a daemon is waited for is long there where one comes, so that a busy test
/// run never makes it late, and short where none comes. No real launch agent and no
/// real daemon is ever touched.
@MainActor
protocol DaemonReadinessTesting {
    var jobs: FakeDaemonJobs { get }
    var daemon: FakeSessionDaemon { get }
    var said: DaemonStandingsSaid { get }
}

/// What the readiness said about whether the daemon can be used, in order.
@MainActor
final class DaemonStandingsSaid {
    var standings: [DaemonStanding] = []
}

/// What finds out whether the daemon can be used.
@MainActor
struct DaemonReadinessMade {
    let readiness: DaemonReadiness

    /// Has the daemon found out as the catalog's Retry does, unless it is known to
    /// be ready, and says whether it is.
    @discardableResult
    func askForTheCatalog() async -> Bool {
        guard !readiness.isReady else {
            return true
        }

        await readiness.pass(isForASession: true)

        return readiness.isReady
    }
}

extension DaemonReadinessTesting {
    typealias Made = DaemonReadinessMade

    static var build: ProgramBuild { ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5") }

    /// Where the agent of this app is copied to.
    static var place: DaemonPlace {
        DaemonPlace(build: .tests, agent: build, agents: "/Users/me/Library/Application Support/Hangar.tests/Agents", socketBase: "/t/")
    }

    /// The label of its launch agent.
    static var label: String { place.label }

    /// The daemon of this app's agent, and one of another build on its socket.
    static var same: DaemonHello { DaemonHello(build: build.text, executable: place.executable, pid: 500) }
    static var other: DaemonHello { DaemonHello(build: "0000000000000000000000000000000000000000", executable: "/elsewhere", pid: 400) }

    /// The daemon of this agent that the system started again after one ended.
    static var reborn: DaemonHello { DaemonHello(build: build.text, executable: place.executable, pid: 501) }

    /// How long a daemon that never comes is waited for.
    static var short: Duration { .milliseconds(50) }

    /// - Parameters:
    ///   - settle: How long the daemon has to answer after something was done
    ///     about it: long, unless the test is about one that does not.
    ///   - systemHold: How long after it last started a daemon the system holds
    ///     back one that ended: none, unless the test is about a daemon that ended
    ///     young.
    ///   - knowsTheAgent: Whether the build of the agent in the app was read.
    func make(
        settle: Duration = .seconds(60),
        knowsTheAgent: Bool = true,
        agent: FakeAgent? = nil,
        agentNumber: Int? = 1
    ) -> Made {
        let readiness = DaemonReadiness(
            jobs: jobs,
            daemon: daemon,
            agent: agent ?? FakeAgent(),
            place: knowsTheAgent ? Self.place : nil,
            times: DaemonReadiness.Times(settle: settle, pause: .milliseconds(5)),
            agentNumber: agentNumber
        )

        readiness.onStanding = { [said] in
            said.standings.append($0)
        }

        return Made(readiness: readiness)
    }

    func count(_ call: FakeSessionDaemon.Call) -> Int {
        daemon.calls.filter { $0 == call }.count
    }

}
