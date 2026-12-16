//
//  ProgramProcessesTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the system says of this user's processes: what a process was started with,
/// and whether one runs from a folder, however the folder's path is written.
struct ProgramProcessesTests {
    @Test func argumentsOfThisProcessAreTheOnesItWasStartedWith() {
        #expect(ProgramProcesses.arguments(of: getpid()) == CommandLine.arguments)
        #expect(ProgramProcesses.arguments(of: -1) == nil)
    }

    /// A session is served by `serve <socket>` or `session serve <socket>`; any
    /// other word, as `attach <socket>`, serves nothing.
    @Test func socketIsServedOnlyByTheWordsOfASession() {
        #expect(ProgramProcesses.servedSocket(in: ["/a/zutto-session", "serve", "/t/A", "--ready-fd", "3"]) == "/t/A")
        #expect(ProgramProcesses.servedSocket(in: ["/a/Zutto Agent", "session", "serve", "/t/A", "--ready-fd", "3"]) == "/t/A")
        #expect(ProgramProcesses.servedSocket(in: ["/a/zutto-session", "attach", "/t/A"]) == nil)
        #expect(ProgramProcesses.servedSocket(in: ["/a/Zutto Agent", "session", "connect", "/t/A"]) == nil)
        #expect(ProgramProcesses.servedSocket(in: ["/a/Zutto Agent", "daemon", "--socket", "/t/d"]) == nil)
        #expect(ProgramProcesses.servedSocket(in: ["/a/zutto-session", "serve"]) == nil)
    }

    /// The holders in a folder are the processes that serve a socket there, with
    /// when each started; this process lists none.
    @Test func holdersInAFolderAreTheSessionsThatServeASocketThere() async throws {
        let folder = try TemporaryFolder.short()

        try await SessionSandbox.run { sandbox in
            let started = try await sandbox.start(on: folder.url.path + "/" + UUID().uuidString)
            let holders = try #require(ProgramProcesses.holders(inside: folder.url.path))

            #expect(holders.map(\.pid) == [started.pid])
            #expect(holders.first?.socket == started.socket)
            #expect(holders.first?.started == ProgramProcesses.started(started.pid))
        }
    }
}
