//
//  DaemonStarterTesting.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay

/// What the tests of what has the sessions on this Mac started share, and what finds
/// out whether the daemon can be used: fake copies and launch agents, a fake daemon
/// and a fake of the app starting a session itself, the daemons' answers, and the two
/// made of them. The tests are about when the agent is installed, what is done about a
/// daemon that does not answer, each once, what only looking may do, when the app
/// starts a session itself, and what is said about who starts them
/// (`DaemonStarter…Tests`).
///
/// How long a daemon is waited for is long there where one comes, so that a busy test
/// run never makes it late, and short where none comes. No real launch agent and no
/// real daemon is ever touched.
@MainActor
protocol DaemonStarterTesting {
    var jobs: FakeDaemonJobs { get }
    var daemon: FakeSessionDaemon { get }
    var ourselves: FakeSessionStarter { get }
    var said: DaemonStandingsSaid { get }
}

/// What the starter said about who starts the sessions, in order.
@MainActor
final class DaemonStandingsSaid {
    var standings: [DaemonStanding] = []
}

/// What finds out whether the daemon can be used, and what has sessions started.
struct DaemonStarterMade {
    let readiness: DaemonReadiness
    let starter: DaemonSessionStarter
}

extension DaemonStarterTesting {
    typealias Made = DaemonStarterMade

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
        systemHold: Duration = .zero,
        knowsTheAgent: Bool = true,
        agent: FakeAgent? = nil,
        agentNumber: Int? = 1,
        otherDaemon: ((String) -> any SessionDaemonAsking)? = nil
    ) -> Made {
        let readiness = DaemonReadiness(
            jobs: jobs,
            daemon: daemon,
            agent: agent ?? FakeAgent(),
            place: knowsTheAgent ? Self.place : nil,
            times: DaemonReadiness.Times(settle: settle, pause: .milliseconds(5), systemHold: systemHold),
            agentNumber: agentNumber,
            otherDaemon: otherDaemon ?? { _ in FakeSessionDaemon() }
        )

        readiness.onStanding = { [said] in
            said.standings.append($0)
        }

        return Made(readiness: readiness, starter: DaemonSessionStarter(readiness: readiness, fallback: ourselves))
    }

    func count(_ call: FakeSessionDaemon.Call) -> Int {
        daemon.calls.filter { $0 == call }.count
    }

    /// The sessions the daemon was asked for, in order.
    var starts: [FakeSessionDaemon.Call] {
        daemon.calls.filter { $0 != .hello && $0 != .sessions }
    }
}
