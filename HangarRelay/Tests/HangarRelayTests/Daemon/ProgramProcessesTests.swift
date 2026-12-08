//
//  ProgramProcessesTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the system says of this user's processes: what a process was started with,
/// and whether one runs from a folder, however the folder's path is written.
struct ProgramProcessesTests {
    @Test func argumentsOfThisProcessAreTheOnesItWasStartedWith() {
        #expect(ProgramProcesses.arguments(of: getpid()) == CommandLine.arguments)
        #expect(ProgramProcesses.arguments(of: -1) == nil)
    }

    /// The temporary folder is `/var/…` to whoever asks, and the system says a
    /// process runs from `/private/var/…`: both are the same folder.
    @Test func programRunFromAFolderIsSeenAsRunningFromItHoweverItsPathIsWritten() async throws {
        let folder = try TemporaryFolder()
        let program = folder.url.appending(path: "sleep")
        let process = Process()

        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/sleep"), to: program)

        process.executableURL = program
        process.arguments = ["30"]

        #expect(!ProgramProcesses.isAnyRunning(inside: folder.url.path))

        try process.run()

        defer {
            process.terminate()
        }

        #expect(ProgramProcesses.isAnyRunning(inside: folder.url.path))
        #expect(ProgramProcesses.isAnyRunning(inside: ProgramProcesses.resolved(folder.url.path)))
        #expect(ProgramProcesses.isAnyRunning(inside: folder.url.path + "/"))

        process.terminate()
        process.waitUntilExit()

        #expect(!ProgramProcesses.isAnyRunning(inside: folder.url.path))
    }

    @Test func pathIsResolvedAsTheSystemHasItOrKeptWhenNothingIsThere() {
        #expect(ProgramProcesses.resolved("/tmp") == "/private/tmp")
        #expect(ProgramProcesses.resolved("/tmp/nothing-is-here-\(UUID().uuidString)").hasPrefix("/tmp/"))
    }

    /// A session is served by `serve <socket>` or `session serve <socket>`; any
    /// other word, as `attach <socket>`, serves nothing.
    @Test func socketIsServedOnlyByTheWordsOfASession() {
        #expect(ProgramProcesses.servedSocket(in: ["/a/hangar-session", "serve", "/t/A", "--ready-fd", "3"]) == "/t/A")
        #expect(ProgramProcesses.servedSocket(in: ["/a/Hangar Agent", "session", "serve", "/t/A", "--ready-fd", "3"]) == "/t/A")
        #expect(ProgramProcesses.servedSocket(in: ["/a/hangar-session", "attach", "/t/A"]) == nil)
        #expect(ProgramProcesses.servedSocket(in: ["/a/Hangar Agent", "session", "connect", "/t/A"]) == nil)
        #expect(ProgramProcesses.servedSocket(in: ["/a/Hangar Agent", "daemon", "--socket", "/t/d"]) == nil)
        #expect(ProgramProcesses.servedSocket(in: ["/a/hangar-session", "serve"]) == nil)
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
