//
//  CatalogEndTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of ending every session: the login job goes.

extension CatalogEndTests {
    /// The login job goes before the answer: nothing starts at the next login.
    @Test func endAllTakesTheLoginJobAway() async throws {
        let served = try await LostSessionsCatalog.served([.lost, .lost])
        let folder = try TemporaryFolder()
        let prefix = "com.secfolder.Zutto.tests.agent."
        let job = folder.url.path + "/" + prefix + "abc.plist"
        let other = folder.url.path + "/com.example.other.plist"

        for file in [job, other] {
            try Data("x".utf8).write(to: URL(fileURLWithPath: file))
        }

        served.keeper.links = CopyLinks(link: nil, loginJob: LoginJob(folder: folder.url.path, copyJob: "/nowhere", prefix: prefix))

        let reply = await served.peer.ask(.end(id: 31, all: true))

        #expect(reply?.status == SessionExitStatus.done)
        #expect(!FileManager.default.fileExists(atPath: job))
        #expect(FileManager.default.fileExists(atPath: other))

        await served.daemon.end()
    }
}
