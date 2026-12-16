//
//  HolderEndingTests+Mac.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

// What is the Mac's of the agent's holders: a start that answers for itself.

extension HolderEndingTests {
    @Test func systemCanBeAskedForADisclaimedStart() {
        #expect(Platform.makesSessionsAnswerForThemselves)
    }

    /// A holder the system would not start disclaimed is said in the log.
    @Test func holderThatDoesNotAnswerForItselfIsSaidInTheLog() async throws {
        let folder = try TemporaryFolder.short()
        let log = LogLines()

        try await SessionSandbox.run { sandbox in
            let holders = Holders(program: .agentUnderTest, kinship: Holders.kinshipUnderTest, folder: folder.url.path, log: log.log, spawn: { socket, _ in
                let started = try? await sandbox.start(on: socket)

                return started.map { .started($0.pid) } ?? .failed(SessionExitStatus.noSession, "no start")
            })

            #expect(await holders.start(socket: folder.url.path + "/" + UUID().uuidString, shell: HolderShell(directory: nil)).pid != nil)
            #expect(log.errors.contains { $0.contains("does not answer for itself") })
        }
    }
}
