//
//  AgentLinkNoAgentTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoAgent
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

        #expect(await run.ended() == .exited(AgentBridge.noAgent))
        #expect(await run.child.complaints.value.contains("Zutto Agent is not running"))
    }

    /// Through a link to a copy, `connect` alone looks for its build's agent. Where
    /// an agent of that build runs, or holds its lock, there is nothing to tell from:
    /// the test then looks no further.
    @Test func connectAloneThroughTheLinkLooksForItsCopysBuild() async throws {
        let copies = try AgentCopies()
        let program = try copies.program("1")
        let bundle = try #require(StableLink.bundle(ofProgram: program))
        let identifier = try #require(Bundle(path: bundle)?.bundleIdentifier)
        let build = SessionBuild(bundleIdentifier: identifier)
        let socket = AgentSocket.path(of: build)
        let link = try LinkRun.link(in: copies.folder, to: program)

        guard !SocketByHand.isSocket(at: socket), !AgentBridge.isHeld(CatalogPlace(of: build).lock) else {
            return
        }

        let run = try LinkRun(link, [DaemonProgram.connectWord])

        #expect(await run.ended() == .exited(AgentBridge.noAgent))
        #expect(await run.child.complaints.value.contains("nobody listens on \(socket)"))
    }
}
