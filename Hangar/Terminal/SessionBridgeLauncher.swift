//
//  SessionBridgeLauncher.swift
//  Hangar
//

import Foundation
import os

/// Starts a program that carries the session protocol on its standard input and
/// output, and speaks the protocol to whatever is at the program's other end, over
/// two pipes.
///
/// ```
/// SessionClient ──► DescriptorTransport ──► pipe ──► program (stdin) ──► session
///       ▲                  ▲                              │
///       └── outputs ◄──────┴──────── pipe ◄──── (stdout) ─┘
/// ```
///
/// This is how a session on another machine is reached: the program is `ssh`, which
/// runs `hangar-session connect <session>` there, and that passes the bytes on to the
/// session's socket (`SystemSSH`). A session on the same Mac is connected to directly
/// (`SessionProcessLauncher`). The tests start `hangar-session connect` with it, here.
///
/// What the program writes to standard error is kept in a file until the program
/// ended, and handed out then: it is what tells why a connection never came to be.
///
/// The program is the app's child, and ends when the app does: when the app quits or
/// crashes, its ends of the pipes close, and the program reads the end of its input.
/// It holds because nobody else holds the pipes (`SessionPipes`). The session it
/// leads to is not the program, and runs on.
final class SessionBridgeLauncher {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    /// The program to start, or `nil` when it is not there.
    private let executable: URL?

    /// Variables the program is started with beside the app's own.
    private let environment: [String: String]

    /// - Parameters:
    ///   - executable: The program to start. Without one, the `hangar-session` that
    ///     comes inside the app, beside the app's own program.
    ///   - environment: Variables the program is started with beside the app's own,
    ///     less what is about the app's own run. A test names the folder of its
    ///     sessions this way.
    init(
        executable: URL? = Bundle.main.url(forAuxiliaryExecutable: "hangar-session"),
        environment: [String: String] = [:]
    ) {
        self.executable = executable
        self.environment = environment
    }

    /// The app's end of the connection through a program that was started, made of
    /// its ends of the two pipes. What goes wrong with it is said in the app's log,
    /// with the process it is about.
    func transport(to child: SessionChild) -> DescriptorTransport {
        DescriptorTransport(reading: child.reading, writing: child.writing, log: .app(logger, process: child.pid))
    }

    /// Starts the program, and hands back what the app has of it. Nothing is said
    /// through it yet: whoever speaks says hello.
    ///
    /// - Parameter arguments: What the program is started with, such as `connect`
    ///   and a session's socket.
    func start(_ arguments: [String]) throws(SessionLaunchError) -> SessionChild {
        guard let executable else {
            throw .missingExecutable
        }

        let name = executable.lastPathComponent
        let complaints: KeptOutput

        do throws(ProcessRunError) {
            complaints = try KeptOutput()
        } catch {
            throw .spawn(reason: error.message)
        }

        let pipes: SessionPipes

        do throws(SessionLaunchError) {
            pipes = try SessionPipes()
        } catch {
            complaints.discard()

            throw error
        }

        let process = Process()
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)

        process.executableURL = executable
        process.arguments = arguments
        process.environment = ShellEnvironment.ofASessionProgram(from: ProcessInfo.processInfo.environment)
            .merging(environment) { _, named in named }
        process.standardInput = FileHandle(fileDescriptor: pipes.childInput, closeOnDealloc: false)
        process.standardOutput = FileHandle(fileDescriptor: pipes.childOutput, closeOnDealloc: false)
        process.standardError = complaints.handle
        process.qualityOfService = .userInitiated

        process.terminationHandler = { _ in
            exited.finish()
        }

        do {
            try process.run()
        } catch {
            pipes.closeAll()
            complaints.discard()

            throw .spawn(reason: error.localizedDescription)
        }

        // From here on the process alone holds its ends, so that its going away is
        // the end of what the app reads.
        pipes.closeChildEnds()

        let pid = process.processIdentifier

        logger.notice("\(name, privacy: .public) carries the session protocol, process \(pid)")

        // The task holds the process until it ended, which takes its end from the
        // system: no process is left behind as one that nobody waited for. What the
        // process complained of is read then, and its file removed.
        let finished = Task {
            for await _ in exits {}

            let end = Self.end(of: process)
            let said = (try? complaints.read()).map { String(decoding: $0, as: UTF8.self) } ?? ""

            complaints.discard()

            self.log(end, of: pid, for: name)

            return (end: end, said: said)
        }

        return SessionChild(
            reading: pipes.fromChild,
            writing: pipes.toChild,
            pid: pid,
            ended: Task { await finished.value.end },
            complaints: Task { await finished.value.said }
        )
    }

    /// How a process that has ended did.
    private static func end(of process: Process) -> SessionChildEnd {
        switch process.terminationReason {
        case .uncaughtSignal:
            .signalled(process.terminationStatus)

        default:
            .exited(process.terminationStatus)
        }
    }

    /// Says in the log how the program ended. One that ends with success went as it
    /// should: the connection through it was over.
    private func log(_ end: SessionChildEnd, of pid: pid_t, for name: String) {
        switch end {
        case .exited(EXIT_SUCCESS):
            logger.notice("\(name, privacy: .public), process \(pid), ended with status 0")

        case .exited(let status):
            logger.error("\(name, privacy: .public), process \(pid), ended with status \(status)")

        case .signalled(let signal):
            logger.error("\(name, privacy: .public), process \(pid), was ended by signal \(signal)")
        }
    }
}
