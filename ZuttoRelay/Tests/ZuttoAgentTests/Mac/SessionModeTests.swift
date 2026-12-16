//
//  SessionModeTests.swift
//  ZuttoTests
//

import AppKit
import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Zutto Agent's program as a session's program: `Zutto Agent session start` leaves a
/// session that runs the agent's program, a window speaks the protocol to it, and
/// `Zutto Agent session end` ends it.
///
/// The program is the one inside the app the tests run in. It never becomes an
/// application: it makes no window and reads nothing of the person's.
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

    @Test func startLeavesASessionThatRunsTheAgentsProgramForWhoeverStartedIt() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startWithAgent()

            #expect(SessionSandbox.isAlive(started.pid))
            #expect(getsid(started.pid) == started.pid)
            #expect(resolved(SystemByHand.executablePath(of: started.pid)) == resolved(SessionSandbox.agentProgram))
            #expect(SystemByHand.responsible(of: started.pid) == SystemByHand.responsible(of: getpid()))
            #expect(SessionSandbox.parent(of: started.pid) != getpid())
        }
    }

    @Test func windowSpeaksToASessionOfTheAgentsProgramAndEndEndsIt() async throws {
        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startWithAgent()
            let client = HolderWindow(transport: try sandbox.transport(to: started.socket), hello: .current)
            let seen = SeenOutputs(client.outputs)

            client.resize(to: .sample)
            client.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

            await waitUntil(timeout: .seconds(20)) { (client.processes?.shell ?? 0) > 0 }

            let cat = try #require(client.processes?.shell)

            sandbox.note(shell: cat, running: "cat")

            // What is typed comes back: the pty echoes it, and `cat` prints it.
            client.write(Array("zutto\n".utf8)[...])

            await waitUntil(timeout: .seconds(20)) { seen.printed.contains("zutto\r\nzutto") }

            #expect(seen.printed.contains("zutto\r\nzutto"))
            // A program in the session has whoever started the session answer for it.
            #expect(SystemByHand.responsible(of: cat) == SystemByHand.responsible(of: getpid()))
            // A session that serves a window is past where an application would
            // be made, and is none to the system.
            #expect(NSRunningApplication(processIdentifier: started.pid) == nil)

            let end = try await sandbox.runAgent(["session", "end", started.socket])

            #expect(end.status == EXIT_SUCCESS)
            #expect(String(decoding: end.output, as: UTF8.self) == "\(started.pid)\n")
            #expect(await isGone(started.pid))
            #expect(await isGone(cat))
            #expect(!FileManager.default.fileExists(atPath: started.socket))
        }
    }

    @Test func whatCannotBeReadIsAnsweredWithTheUsageUnderTheAgentsName() async throws {
        try await SessionSandbox.run { sandbox in
            let run = try await sandbox.runAgent(["session", "stdio"])

            #expect(run.status == EX_USAGE)
            #expect(run.output.isEmpty)
            #expect(String(decoding: run.errors, as: UTF8.self) == SessionCommand.usage(of: DaemonProgram.sessionName))
        }
    }
}
