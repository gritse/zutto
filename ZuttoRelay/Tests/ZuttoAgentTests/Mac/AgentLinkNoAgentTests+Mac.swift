//
//  AgentLinkNoAgentTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of `connect` through the link with no agent: a copy's bundle.

extension AgentLinkNoAgentTests {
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
