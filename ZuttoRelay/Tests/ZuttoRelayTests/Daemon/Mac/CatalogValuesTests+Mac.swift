//
//  CatalogValuesTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the catalog's values: its place and its socket for a build.

extension CatalogValuesTests {
    @Test func catalogAndItsLockAreInTheBuildsFolderInApplicationSupport() {
        let support = URL(fileURLWithPath: "/Users/me/Library/Application Support")
        let release = CatalogPlace(of: .release, in: support)
        let debug = CatalogPlace(of: .debug, in: support)

        #expect(release.file == "/Users/me/Library/Application Support/Zutto/Catalog/catalog.json")
        #expect(release.lock == "/Users/me/Library/Application Support/Zutto/Catalog/lock")
        #expect(debug.file == "/Users/me/Library/Application Support/Zutto.debug/Catalog/catalog.json")
        #expect(debug.lock == "/Users/me/Library/Application Support/Zutto.debug/Catalog/lock")
    }

    @Test func agentListensOnOneSocketForEachBuildBesideItsSessions() {
        #expect(AgentSocket.path(of: .release, in: "/var/folders/xy/T/") == "/var/folders/xy/T/zutto/agent")
        #expect(AgentSocket.path(of: .debug, in: "/var/folders/xy/T/") == "/var/folders/xy/T/zutto-debug/agent")
        #expect(AgentSocket.path(of: .debug).hasPrefix(DaemonSocket.userTemporaryFolder))
    }

    /// The agent's socket is beside the daemon's, also for a daemon on a socket of
    /// its own.
    @Test func agentSocketIsBesideTheDaemonsSocket() {
        let build = ProgramBuild(text: "bc945e6c102b83b836e3e92d5a008b9c773810b5")
        let daemon = DaemonSocket.path(of: .debug, agent: build, in: "/var/folders/xy/T/")

        #expect(AgentSocket.path(besideDaemon: daemon) == AgentSocket.path(of: .debug, in: "/var/folders/xy/T/"))
        #expect(AgentSocket.path(besideDaemon: "/t/tests/d") == "/t/tests/agent")
    }
}
