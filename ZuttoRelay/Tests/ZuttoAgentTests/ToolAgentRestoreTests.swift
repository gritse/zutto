//
//  ToolAgentRestoreTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A Linux machine that restarted: nothing of the agent runs until a connection comes,
/// and the agent `connect` starts then brings every session of its catalog back, each
/// in its directory, typed the line that resumes its Claude Code when it had one.
/// The holders' shells are the account's login shell, which reads the profile of the
/// test's home folder: it finds a `claude` of the test's there, which writes what it
/// was started with into the directory it runs in. A login shell that reads no
/// `~/.profile` (zsh, fish, csh) would not find it: the test is left out there.
@Suite(.enabled(if: Platform.toolIsTheAgent))
@MainActor
struct ToolAgentRestoreTests {
    /// Whether the account's login shell reads `~/.profile`: the shells of `sh`'s
    /// family do.
    private nonisolated static var loginShellReadsProfile: Bool {
        let shell = HostAccount.current.map { URL(fileURLWithPath: $0.shell).lastPathComponent }

        return ["sh", "bash", "dash", "ash", "ksh", "mksh", "busybox"].contains(shell ?? "sh")
    }

    @Test(.enabled(if: loginShellReadsProfile, "the account's login shell reads no ~/.profile, where the test puts its claude on the PATH"))
    func agentStartedAfterARestartBringsEverySessionBackWithItsClaudeCode() async throws {
        try await SessionSandbox.run { sandbox in
            let agent = try ToolAgentPlace(sandbox)
            let home = agent.home.url.path
            let resumed = "11111111-2222-4333-8444-555566667777"
            let started = "22222222-3333-4444-8555-666677778888"
            let workspace = UUID().uuidString
            let sessions = [UUID().uuidString, UUID().uuidString, UUID().uuidString]
            let folders = (0..<3).map { home + "/project-\($0)" }

            for folder in folders {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
            }

            try FileManager.default.createDirectory(atPath: home + "/bin", withIntermediateDirectories: true)
            try #"PATH="$HOME/bin:$PATH"; export PATH"#.write(toFile: home + "/.profile", atomically: true, encoding: .utf8)
            try "#!/bin/sh\necho claude \"$@\" >> typed\n".write(toFile: home + "/bin/claude", atomically: true, encoding: .utf8)
            chmod(home + "/bin/claude", 0o755)

            // The first has a conversation to resume; the second's Claude Code never
            // wrote one, and starts anew.
            try FileManager.default.createDirectory(atPath: home + "/.claude/projects/p", withIntermediateDirectories: true)
            try Data().write(to: URL(fileURLWithPath: home + "/.claude/projects/p/\(resumed).jsonl"))

            let run = try agent.connect()

            run.transport.send(LinkRun.hello)

            let first = try #require(await agent.reply(on: run, to: nil)?.pid)

            agent.note(first)
            run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 2, CatalogWorkspace(id: workspace, number: 1))))
            #expect(await agent.reply(on: run, to: 2)?.status == SessionExitStatus.done)

            for (index, session) in sessions.enumerated() {
                run.transport.send(DaemonLine.encoded(CatalogRequest.create(id: 3 + index, session: session, in: workspace, directory: folders[index])))
                #expect(await agent.reply(on: run, to: 3 + index)?.status == SessionExitStatus.done)
            }

            let holders = agent.holders()

            #expect(holders.count == 3)

            // The machine restarts: every process goes, and `/tmp` with them.
            for pid in [first] + holders.map(\.pid) {
                SystemByHand.kill(pid, SIGKILL)
            }

            await waitUntil { !sandbox.isAlive(first) && agent.holders().isEmpty }
            run.transport.close()
            _ = await run.ended()
            try FileManager.default.removeItem(atPath: agent.places.socketFolder)

            // What the tracker had found of their Claude Code.
            let file = CatalogFile(place: agent.places.catalog)
            var catalog = try file.read()

            for (index, id) in [resumed, started].enumerated() {
                catalog.sessions = catalog.sessions.map { session in
                    var session = session

                    if session.id == sessions[index] {
                        session.claude = CatalogClaude(id: id)
                    }

                    return session
                }
            }

            try file.write(catalog)

            for folder in folders {
                try? FileManager.default.removeItem(atPath: folder + "/typed")
            }

            // The first connection afterwards.
            let again = try agent.connect()

            again.transport.send(LinkRun.hello)

            let second = try #require(await agent.reply(on: again, to: nil)?.pid)

            agent.note(second)

            func typed(_ index: Int) -> String? {
                try? String(contentsOfFile: folders[index] + "/typed", encoding: .utf8)
            }

            // Each is typed its line at its shell's first prompt, five seconds after
            // its start at the latest.
            await waitUntil(timeout: .seconds(30)) {
                agent.holders().count == 3 && typed(0) != nil && typed(1) != nil
            }

            // One at a time: each is told restarted once its holder listens.
            var states: [CatalogSessionState?] = []

            for id in 2..<42 {
                again.transport.send(DaemonLine.encoded(CatalogRequest.list(id: id)))

                let listed = await agent.reply(on: again, to: id)

                states = sessions.map { session in listed?.sessions?.first { $0.id == session }?.state }

                guard states != [.running, .running, .running] else {
                    break
                }

                try await Task.sleep(for: .milliseconds(500))
            }

            #expect(states == [.running, .running, .running])
            #expect(Set(agent.holders().map(\.pid)).isDisjoint(with: holders.map(\.pid)))
            #expect(typed(0) == "claude --resume \(resumed)\n")
            #expect(typed(1) == "claude\n")
            #expect(typed(2) == nil)

            again.transport.close()
            _ = await again.ended()
        }
    }
}
