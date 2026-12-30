//
//  SystemSSHTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelayTestSupport

/// What the system's own `ssh` is told by its process id: it is killed, and a process that
/// is no `ssh` is not. The `ssh` of the test reaches nobody: the program for its way
/// only waits.
@MainActor
struct SystemSSHTests {
    private func started(_ executable: String, _ arguments: [String]) throws -> Process {
        let process = Process()

        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()

        return process
    }

    @Test func anSSHIsKilled() async throws {
        let process = try started("/usr/bin/ssh", ["-F", "none", "-o", "ProxyCommand=/bin/sleep 60", "nobody.invalid", "true"])

        SystemSSH().kill(process.processIdentifier)
        await waitUntil(timeout: .seconds(30)) { !process.isRunning }

        #expect(!process.isRunning)
        #expect(process.terminationReason == .uncaughtSignal)
    }

    @Test func aProcessThatIsNoSSHIsLeftAlone() async throws {
        let process = try started("/bin/sleep", ["60"])

        SystemSSH().kill(process.processIdentifier)
        try? await Task.sleep(for: .milliseconds(200))

        #expect(process.isRunning)

        process.terminate()
    }

    /// Neither a process group nor every process, which these stand for in the system's call.
    @Test(arguments: [Int32(0), -1])
    func whatIsNoProcessIDDoesNothing(pid: Int32) {
        SystemSSH().kill(pid)
    }
}
