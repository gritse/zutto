//
//  DaemonStarterTesting.swift
//  HangarTests
//

import Foundation
@testable import Hangar
@testable import HangarRelay

/// What the tests of what has the sessions on this Mac started share, and what finds
/// out whether the daemon can be used: a fake agent, a fake daemon and a fake of the
/// app starting a session itself, the daemons' answers, and the two made of them.
/// The tests are about when the agent is registered, what is done about a daemon that
/// is another build, another copy's or does not answer, each once, what only looking
/// may do, when the app starts a session itself, and what is said about who starts
/// them (`DaemonStarter…Tests`).
///
/// How long a daemon is waited for is long there where one comes, so that a busy test
/// run never makes it late, and short where none comes. The real agent and the real
/// daemon are never touched.
@MainActor
protocol DaemonStarterTesting {
    var agent: FakeLaunchAgent { get }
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

    static var program: String { "/Applications/Hangar.app/Contents/MacOS/Hangar" }
    static var build: ProgramBuild { ProgramBuild(text: "this-build") }

    /// A daemon of this build, one that an update of this app left behind, and one
    /// of another copy of the app.
    static var same: DaemonHello { DaemonHello(build: "this-build", executable: program, pid: 500, disclaims: true) }
    static var older: DaemonHello { DaemonHello(build: "older-build", executable: program, pid: 400, disclaims: true) }
    static var otherCopy: DaemonHello { DaemonHello(build: "older-build", executable: "/Users/me/Build/Hangar.app/Contents/MacOS/Hangar", pid: 300) }

    /// The daemon of this very build, whose program is where the app was before it
    /// was moved: what it says of its build is the same.
    static var leftBehind: DaemonHello { DaemonHello(build: "this-build", executable: "/Users/me/Downloads/Hangar.app/Contents/MacOS/Hangar", pid: 200) }

    /// The daemon of this build that the system started again after one ended.
    static var reborn: DaemonHello { DaemonHello(build: "this-build", executable: program, pid: 501, disclaims: true) }

    /// How long a daemon that never comes is waited for.
    static var short: Duration { .milliseconds(50) }

    /// - Parameters:
    ///   - settle: How long the daemon has to answer after something was done
    ///     about it: long, unless the test is about one that does not.
    ///   - restartHold: How long after a restart was asked for the system is
    ///     left to start the daemon.
    ///   - systemHold: How long after it last started a daemon the system holds
    ///     back one that ended: none, unless the test is about a daemon that ended
    ///     young.
    func make(settle: Duration = .seconds(60), restartHold: Duration = .seconds(60), systemHold: Duration = .zero) -> Made {
        let readiness = DaemonReadiness(
            agent: agent,
            daemon: daemon,
            build: Self.build,
            executable: Self.program,
            files: FakeProgramFiles(),
            times: DaemonReadiness.Times(settle: settle, pause: .milliseconds(5), restartHold: restartHold, systemHold: systemHold)
        )

        readiness.onStanding = { [said] in
            said.standings.append($0)
        }

        return Made(readiness: readiness, starter: DaemonSessionStarter(readiness: readiness, daemon: daemon, fallback: ourselves))
    }

    func count(_ call: FakeSessionDaemon.Call) -> Int {
        daemon.calls.filter { $0 == call }.count
    }

    /// The sessions the daemon was asked for, in order.
    var starts: [FakeSessionDaemon.Call] {
        daemon.calls.filter { $0 != .hello && $0 != .restart }
    }
}
