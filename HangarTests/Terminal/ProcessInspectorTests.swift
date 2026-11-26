//
//  ProcessInspectorTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// These tests ask the system about real processes: a `sleep` they start in a temporary
/// folder and end again, and the test process itself. No shell is started.
struct ProcessInspectorTests {
    @Test func directoryOfAProcessIsTheOneItWasStartedIn() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "HangarTests-\(UUID().uuidString)")

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let process = Process()

        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        process.currentDirectoryURL = folder

        try process.run()

        defer {
            process.terminate()
            try? FileManager.default.removeItem(at: folder)
        }

        // The system gives the path with its links resolved: /private/var for /var.
        let resolved = try #require(realpath(folder.path, nil))

        defer {
            free(resolved)
        }

        #expect(ProcessInspector.currentDirectory(of: process.processIdentifier) == String(cString: resolved))
    }

    @Test func processThatIsStillACopyOfTheAppHasNoDirectoryYet() {
        // The test process runs the app's own executable, as a shell does right after
        // it was split off and before it became the shell.
        #expect(ProcessInspector.currentDirectory(of: getpid()) == nil)
    }

    @Test func processOfAnotherUserHasNoDirectory() {
        // launchd, which belongs to root.
        #expect(ProcessInspector.currentDirectory(of: 1) == nil)
    }

    @Test func noShellIsNotInTheForeground() {
        #expect(!ProcessInspector.isShellInForeground(shell: 0, descriptor: -1))
    }

    @Test func shellWithoutATerminalIsNotInTheForeground() {
        #expect(!ProcessInspector.isShellInForeground(shell: getpid(), descriptor: -1))
    }

    @Test func noProcessHasNoDirectory() {
        #expect(ProcessInspector.currentDirectory(of: 0) == nil)
    }
}
