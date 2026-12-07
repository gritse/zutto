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
}
