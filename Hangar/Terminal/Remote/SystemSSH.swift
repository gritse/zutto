//
//  SystemSSH.swift
//  Hangar
//

import Foundation
import os

/// The system's own `ssh`, started as a program with an argument list. Everything in
/// the person's ssh setup applies to it: their `~/.ssh/config`, their keys and agent,
/// their jump hosts.
///
/// It is started with the app's environment, less what is about the app's own run
/// (`ShellEnvironment.ofASessionProgram`), which leaves it the agent's socket.
final class SystemSSH: SSHRunning {
    private static let executable = URL(fileURLWithPath: "/usr/bin/ssh")

    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Remote")
    private let bridges = SessionBridgeLauncher(executable: SystemSSH.executable)

    /// The programs that were started and are waited for by nobody, each held until
    /// it ended, which takes its end from the system.
    private var spawned: [Int32: Process] = [:]

    private var environment: [String: String] {
        ShellEnvironment.ofASessionProgram(from: ProcessInfo.processInfo.environment)
    }

    func run(_ arguments: [String], timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        try await ProcessRunner.result(
            of: Self.executable.path,
            arguments: arguments,
            environment: environment,
            timeout: timeout
        )
    }

    func bridge(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        try bridges.start(arguments)
    }

    func spawn(_ arguments: [String]) {
        let process = Process()

        process.executableURL = Self.executable
        process.arguments = arguments
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        process.terminationHandler = { [weak self, logger] process in
            let pid = process.processIdentifier
            let status = process.terminationStatus

            // Nobody waits for it. How it ended is in the log, for whoever looks
            // for a session that was to be ended and still runs.
            if status == EXIT_SUCCESS {
                logger.notice("ssh, process \(pid), which nobody waited for, ended with status 0")
            } else {
                logger.error("ssh, process \(pid), which nobody waited for, ended with status \(status)")
            }

            Task { @MainActor in
                self?.spawned[pid] = nil
            }
        }

        do {
            try process.run()
        } catch {
            logger.error("ssh could not be started: \(error.localizedDescription, privacy: .public)")

            return
        }

        spawned[process.processIdentifier] = process
    }
}
