//
//  AgentLinkAttachTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// `attach <socket>` through the stable link, as Zutto on another Mac shows a tab of
/// this one: the session protocol travels both ways; a socket nobody listens on ends
/// with 69 and says so.
@Suite(.serialized)
@MainActor
struct AgentLinkAttachTests {
    @Test func attachCarriesTheSessionProtocolToAHolder() async throws {
        let folder = try TemporaryFolder()
        let link = try LinkRun.link(in: folder, to: SessionSandbox.agentProgram)

        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.startWithAgent()
            let run = try LinkRun(link, [DaemonProgram.attachWord, started.socket], reads: false)
            let window = HolderWindow(transport: run.transport, hello: .current)

            window.resize(to: .sample)
            window.start(executable: "/bin/cat", environment: ["LANG=en_US.UTF-8"], name: "cat", directory: "/")

            await waitUntil(timeout: .seconds(20)) { (window.processes?.shell ?? 0) > 0 }

            let shell = try #require(window.processes?.shell)

            sandbox.note(shell: shell, running: "cat")
            window.close()

            #expect(await run.ended() == .exited(EXIT_SUCCESS))
        }
    }

    @Test func attachToASocketNobodyListensOnEndsWith69() async throws {
        let folder = try TemporaryFolder.short()
        let link = try LinkRun.link(in: folder, to: SessionSandbox.agentProgram)
        let run = try LinkRun(link, [DaemonProgram.attachWord, folder.url.path + "/8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91"])

        #expect(await run.ended() == .exited(SessionExitStatus.noSession))
        #expect(await run.child.complaints.value.contains("no session listens on"))
    }
}
