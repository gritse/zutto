//
//  DaemonLauncherTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The whole way a tab on the relay takes on this Mac, through a real daemon: the
/// launcher asks a daemon of the sandbox's own for the session, connects to the
/// session's socket, and finds the session again as a launch of the app would.
///
/// The daemon is Hangar Agent's program with `daemon --socket`, the test's child. The
/// copies and launch agents the starter is handed are a fake: nothing is copied or
/// bootstrapped.
@Suite(.serialized)
@MainActor
struct DaemonLauncherTests {
    private let tab = tabID(1, 1)

    @Test func launchedSessionIsTheDaemonsChildAndTheTabSpeaksToIt() async throws {
        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon()
            let launcher = sandbox.makeLauncher(asking: daemon)
            let launched = sandbox.launch(for: tab, with: launcher)
            let seen = SeenOutputs(launched.session)

            launched.session.resize(to: .sample)
            launched.session.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

            await waitUntil(timeout: .seconds(20)) { (launched.session.processes?.shell ?? 0) > 0 }

            let cat = try #require(launched.session.processes?.shell)

            sandbox.note(shell: cat, running: "cat")
            launched.session.write(Array("hangar\n".utf8)[...])

            await waitUntil(timeout: .seconds(20)) { seen.printed.contains("hangar\r\nhangar") }

            #expect(seen.printed.contains("hangar\r\nhangar"))
            #expect(launched.session.loss == nil)

            let session = try #require(launcher.connected[launched.id]?.mark?.pid)

            #expect(SessionSandbox.parent(of: session) == daemon.pid)
            // Started disclaimed: the session answers for itself and its programs.
            #expect(SystemByHand.responsible(of: session) == session)
            #expect(SystemByHand.responsible(of: cat) == session)

            // A launch of the app later, with the daemon gone: the session is
            // found by its socket, whoever started it.
            launched.session.close()
            SystemByHand.kill(daemon.pid, SIGKILL)

            let found = sandbox.makeLauncher().rejoin(launched.id, for: tab)

            await waitUntil(timeout: .seconds(20)) { found.processes?.shell == cat }

            #expect(found.processes?.shell == cat)
            #expect(found.loss == nil)

            found.terminate()
            found.close()
        }
    }

    @Test func eachTabsSessionIsStartedByTheDaemon() async throws {
        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon()
            let launcher = sandbox.makeLauncher(asking: daemon)
            let launched = (1...6).map { sandbox.launch(for: tabID(1, $0), with: launcher) }

            await waitUntil(timeout: .seconds(30)) { launcher.launchesUnderWay == 0 }

            let sessions = launched.compactMap { launcher.connected[$0.id]?.mark?.pid }

            #expect(sessions.count == 6)
            #expect(Set(sessions).count == 6)
            #expect(sessions.allSatisfy { SessionSandbox.parent(of: $0) == daemon.pid })
            #expect(launched.allSatisfy { $0.session.loss == nil })

            // A session without a shell ends when its window lets go.
            for session in launched {
                session.session.close()
            }
        }
    }
}
