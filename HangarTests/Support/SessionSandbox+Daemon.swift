//
//  SessionSandbox+Daemon.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar
@testable import HangarRelay
@testable import HangarRelayTestSupport

// A daemon in the sandbox: Hangar Agent's program started with `daemon --socket`, on a
// socket in the tests' folder, as the test's child. It is never the daemon of a build,
// which the system starts: no test bootstraps, starts or stops that one.

extension SessionDaemonConnection.Limits {
    /// Limits no busy test run reaches.
    static let patient = SessionDaemonConnection.Limits(hello: .seconds(60), start: .seconds(60), sessions: .seconds(60))
}

extension SessionSandbox {
    /// A daemon a test started.
    struct StartedDaemon {
        let process: Process
        let socket: String

        var pid: pid_t {
            process.processIdentifier
        }

        /// Asks this daemon, and waits long for its answers: at the start of a
        /// full run every core is busy for seconds.
        @MainActor var connection: SessionDaemonConnection {
            SessionDaemonConnection(path: socket, limits: .patient)
        }

        /// Waits for the daemon's end, and says what it exited with, or `nil` when
        /// it has not ended in time or was ended by a signal.
        @MainActor func exitStatus() async -> Int32? {
            await waitUntil(timeout: .seconds(20)) { !process.isRunning }

            guard !process.isRunning, process.terminationReason == .exit else {
                return nil
            }

            return process.terminationStatus
        }
    }

    /// Starts a daemon on a new socket in the tests' folder, waits until it
    /// listens, and has it killed afterwards. The sessions it starts are the
    /// test's to note, or are found through their sockets.
    ///
    /// - Parameters:
    ///   - program: Hangar Agent's program to start: a copy a test made in a folder
    ///     of its own, or with `nil` the one inside the app the tests run in.
    ///   - catalog: The folder of the catalog it keeps, or `nil` for none.
    ///   - socket: Where it listens, or `nil` for a new socket in the tests' folder.
    ///     A daemon that keeps a catalog has its sessions there too, and looks at
    ///     every holder in that folder: one in a folder of the test's own
    ///     (`TemporaryFolder.short()`) leaves other tests' sessions alone.
    ///   - agent: The build number a daemon with a catalog says it is, or `nil` for
    ///     its bundle's.
    ///   - listens: Whether it is waited for until it listens: one that leaves the
    ///     catalog to a newer agent never does.
    ///   - holderShell: What the holders of a daemon with a catalog start as their
    ///     shell: `cat`, which stays, unless a test says otherwise.
    func startDaemon(
        program: String? = nil,
        catalog: String? = nil,
        socket: String? = nil,
        agent: Int? = nil,
        listens: Bool = true,
        holderShell: String = "/bin/cat"
    ) async throws -> StartedDaemon {
        let socket = socket ?? newSocket()
        let process = Process()

        process.executableURL = URL(fileURLWithPath: program ?? Self.agentProgram)
        process.arguments = [DaemonProgram.daemonWord, DaemonProgram.socketOption, socket]
            + (catalog.map { [DaemonProgram.catalogOption, $0] } ?? [])
            + (agent.map { [DaemonProgram.agentOption, String($0)] } ?? [])
            // Its holders run `cat`, as a test's shells do, not the account's shell.
            + (catalog == nil ? [] : [DaemonProgram.holderShellOption, holderShell])
        process.environment = ToolRun.usualEnvironment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        try process.run()

        let pid = process.processIdentifier

        afterwards.append {
            SystemByHand.kill(pid, SIGKILL)
        }

        if listens {
            await waitUntil(timeout: .seconds(20)) { SocketByHand.isSocket(at: socket) }

            try #require(SocketByHand.isSocket(at: socket), "the daemon does not listen")
        }

        return StartedDaemon(process: process, socket: socket)
    }
}
