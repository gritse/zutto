//
//  SessionDaemonProgramTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the real daemon: the build of its bundle.

extension SessionDaemonProgramTests {
    @Test func helloNamesTheBuildAndTheProgramTheDaemonRuns() async throws {
        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon()
            let program = SessionSandbox.agentProgram
            let hello = try await daemon.connection.hello()

            #expect(hello.pid == daemon.pid)
            #expect(hello.executable == program)
            #expect(hello.build == ProgramBuild(bundle: try #require(StableLink.bundle(ofProgram: program)))?.text)
            #expect(hello.build != nil)
        }
    }
}
