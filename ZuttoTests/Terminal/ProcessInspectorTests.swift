//
//  ProcessInspectorTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// These tests ask the system about real processes: a `sleep` they start in a temporary
/// folder and end again, and the test process itself. No shell is started.
struct ProcessInspectorTests {
    @Test func directoryOfAProcessIsTheOneItWasStartedIn() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ZuttoTests-\(UUID().uuidString)")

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

    @Test func noShellRunsNothing() {
        let none = ShellProcesses(shell: 0, foreground: 0)

        #expect(ProcessInspector.runningProcess(of: none) == nil)
        #expect(ProcessInspector.foregroundProgram(of: none) == nil)
    }

    /// This process stands in for a program the shell runs in the foreground.
    @Test func programInTheForegroundIsTheOneTheShellRuns() throws {
        let processes = ShellProcesses(shell: getppid(), foreground: getpid())
        let program = try #require(ProcessInspector.foregroundProgram(of: processes))

        #expect(program.pid == getpid())
        #expect(ProcessInspector.runningProcess(of: processes) == (program.executable as NSString).lastPathComponent)
    }

    @Test func shellAtItsPromptHasNoProgramInTheForeground() {
        let processes = ShellProcesses(shell: getpid(), foreground: getpid())

        #expect(ProcessInspector.foregroundProgram(of: processes) == nil)
    }

    @Test func noProcessHasNoDirectory() {
        #expect(ProcessInspector.currentDirectory(of: 0) == nil)
    }

    // MARK: Environment

    /// The process asked about is this one. The system keeps the environment of its own
    /// programs, such as `/bin/sleep`, to itself, so one of those cannot stand in.
    @Test func environmentOfAProcessIsTheOneItWasStartedWith() throws {
        let environment = ProcessInspector.environment(of: getpid())
        let home = try #require(ProcessInfo.processInfo.environment["HOME"])

        #expect(environment["HOME"] == home)
        #expect(environment["PATH"] == ProcessInfo.processInfo.environment["PATH"])
    }

    @Test func processThatIsNotThereHasNoEnvironment() {
        #expect(ProcessInspector.environment(of: 0).isEmpty)
        #expect(ProcessInspector.environment(of: -1).isEmpty)
    }

    /// What the system keeps of a process's start, as bytes: the number of arguments,
    /// the executable's path with padding, the arguments, the variables.
    private func arguments(count: Int32, _ parts: String...) -> ArraySlice<UInt8> {
        var bytes = withUnsafeBytes(of: count.littleEndian, Array.init)

        for part in parts {
            bytes += Array(part.utf8) + [0]
        }

        return bytes[...]
    }

    @Test func variablesFollowTheArguments() {
        let bytes = arguments(count: 2, "/bin/claude", "", "", "claude", "--resume", "A=1", "B=two words")

        #expect(ProcessInspector.environment(inArguments: bytes) == ["A": "1", "B": "two words"])
    }

    /// An argument can be empty, and can look like a variable.
    @Test func argumentsAreCountedNotGuessed() {
        let bytes = arguments(count: 3, "/bin/claude", "claude", "", "X=not a variable", "A=1")

        #expect(ProcessInspector.environment(inArguments: bytes) == ["A": "1"])
    }

    @Test func processWithoutVariablesHasNone() {
        #expect(ProcessInspector.environment(inArguments: arguments(count: 1, "/bin/claude", "claude")).isEmpty)
    }

    @Test(arguments: [[], [1], [1, 0, 0, 0]] as [[UInt8]])
    func whatIsTooShortToHoldAnythingHasNoVariables(bytes: [UInt8]) {
        #expect(ProcessInspector.environment(inArguments: bytes[...]).isEmpty)
    }
}
