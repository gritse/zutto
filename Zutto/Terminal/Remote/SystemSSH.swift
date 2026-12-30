//
//  SystemSSH.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

/// The system's own `ssh`, started as a program with an argument list. Everything in
/// the person's ssh setup applies to it: their `~/.ssh/config`, their keys and agent,
/// their jump hosts.
///
/// It is started with the app's environment, less what is about the app's own run
/// (`ShellEnvironment.ofASessionProgram`), which leaves it the agent's socket.
final class SystemSSH: SSHRunning {
    private static let executable = URL(fileURLWithPath: "/usr/bin/ssh")

    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")
    /// What `ssh` ends with in the ordinary course of working on another machine:
    /// what it carried came to its end, no session listened there any more, or the
    /// connection went, with the machine or because it was ended here. None of them
    /// is an error by itself: what each means for a tab is `RemoteStatus`'s to say,
    /// and the log of the sessions on other machines says it.
    private static let ordinaryStatuses: Set<Int32> = [SessionExitStatus.done, SessionExitStatus.noSession, RemoteStatus.sshFailed]

    private let bridges = SessionBridgeLauncher(executable: SystemSSH.executable, ordinaryStatuses: SystemSSH.ordinaryStatuses)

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

    func run(_ arguments: [String], input: Data, timeout: Duration) async throws(ProcessRunError) -> ProcessRun {
        try await ProcessRunner.result(
            of: Self.executable.path,
            arguments: arguments,
            environment: environment,
            input: input,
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
            if Self.ordinaryStatuses.contains(status) {
                logger.notice("ssh, process \(pid), which nobody waited for, ended with status \(status)")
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

    func kill(_ pid: Int32) {
        var path = [UInt8](repeating: 0, count: Int(MAXPATHLEN))
        let length = pid > 0 ? proc_pidpath(pid, &path, UInt32(path.count)) : 0

        guard length > 0, String(decoding: path.prefix(Int(length)), as: UTF8.self) == Self.executable.path else {
            logger.error("Process \(pid) is no ssh any more, and is left alone")

            return
        }

        Darwin.kill(pid, SIGKILL)
        logger.notice("ssh, process \(pid), did not end when it was told to, and was killed")
    }
}
