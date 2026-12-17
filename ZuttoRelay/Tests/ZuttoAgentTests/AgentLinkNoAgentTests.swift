//
//  AgentLinkNoAgentTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// `connect` through the stable link with no agent: 69, and a line that names the
/// socket. Asked with nothing after it, as step 9 asks it through `ssh`, the program
/// finds its copy through the link, and the build from the copy's bundle: the socket
/// it names is that build's.
@Suite(.serialized)
@MainActor
struct AgentLinkNoAgentTests {
    @Test func noAgentEndsWith69AndSaysSo() async throws {
        let copies = try AgentCopies()
        let link = try LinkRun.link(in: copies.folder, to: SessionSandbox.agentProgram)
        let run = try LinkRun(link, [DaemonProgram.connectWord, DaemonProgram.socketOption, copies.agentSocket, DaemonProgram.catalogOption, copies.catalog.url.path])

        // Zutto Agent on a Mac; on Linux the program's own.
        let agent = Platform.toolIsTheAgent ? AgentBridge.itsAgent : AgentBridge.zuttoAgent

        #expect(await run.ended() == .exited(AgentBridge.noAgent))
        #expect(await run.child.complaints.value.contains("\(agent) is not running"))
    }
}
