//
//  SessionModeTests.swift
//  HangarTests
//

import AppKit
import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// The app's own program as a session's program: `Hangar session start` leaves a
/// session that runs the app's program and answers for itself to the system's privacy,
/// a window speaks the protocol to it, and `Hangar session end` ends it.
///
/// The program is the one the tests run in, started a second time. Started with
/// `session` it never becomes an application: it makes no window and reads nothing of
/// the person's.
///
/// A session outlives the test that started it, so every test runs inside
/// `SessionSandbox.run`, which ends what the test started and removes its sockets.
///
/// The tests run one after the other: each starts processes.
@Suite(.serialized)
@MainActor
struct SessionModeTests {
    private func isGone(_ pid: pid_t) async -> Bool {
        await waitUntil(timeout: .seconds(20)) { !SessionSandbox.isAlive(pid) }

        return !SessionSandbox.isAlive(pid)
    }

    /// The file a path leads to, with every link on the way followed.
    private func resolved(_ path: String?) -> String? {
        path.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
    }

    @Test func startLeavesASessionThatRunsTheAppsProgramAndAnswersForItself() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startWithApp()

            #expect(SessionSandbox.isAlive(started.pid))
            #expect(getsid(started.pid) == started.pid)
            #expect(resolved(SystemByHand.executablePath(of: started.pid)) == resolved(try SessionSandbox.appProgram))
            #expect(SystemByHand.responsible(of: started.pid) == started.pid)
            #expect(SessionSandbox.parent(of: started.pid) != getpid())
        }
    }

    @Test func windowSpeaksToASessionOfTheAppsProgramAndEndEndsIt() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startWithApp()
            let client = SessionClient(transport: try sandbox.transport(to: started.socket), hello: .current)
            let seen = SeenOutputs(client)

            client.resize(to: .sample)
            client.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

            await waitUntil(timeout: .seconds(20)) { (client.processes?.shell ?? 0) > 0 }

            let cat = try #require(client.processes?.shell)

            sandbox.note(shell: cat, running: "cat")

            // What is typed comes back: the pty echoes it, and `cat` prints it.
            client.write(Array("hangar\n".utf8)[...])

            await waitUntil(timeout: .seconds(20)) { seen.printed.contains("hangar\r\nhangar") }

            #expect(seen.printed.contains("hangar\r\nhangar"))
            // A program in the session has the session answer for it.
            #expect(SystemByHand.responsible(of: cat) == started.pid)
            // A session that serves a window is past where an application would
            // be made, and is none to the system.
            #expect(NSRunningApplication(processIdentifier: started.pid) == nil)

            let end = try await sandbox.runApp(["session", "end", started.socket])

            #expect(end.status == EXIT_SUCCESS)
            #expect(String(decoding: end.output, as: UTF8.self) == "\(started.pid)\n")
            #expect(await isGone(started.pid))
            #expect(await isGone(cat))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
        }
    }

    @Test func whatCannotBeReadIsAnsweredWithTheUsageUnderTheAppsName() async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runApp(["session", "stdio"])

            #expect(run.status == EX_USAGE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == SessionCommand.usage(of: "Hangar session"))
        }
    }
}
