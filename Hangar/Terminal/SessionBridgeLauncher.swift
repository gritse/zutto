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
/// This is how a session on another host is reached (0.5): the program is `ssh`,
/// which runs `hangar-session connect <socket>` there, and that passes the bytes on
/// to the session's socket. The app does not call it yet: a session on the same Mac
/// is connected to directly (`SessionProcessLauncher`). The tests start
/// `hangar-session connect` with it, here.
///
/// The program is the app's child, and ends when the app does: when the app quits or
/// crashes, its ends of the pipes close, and the program reads the end of its input.
/// It holds because nobody else holds the pipes (`SessionPipes`). The session it
/// leads to is not the program, and runs on.
final class SessionBridgeLauncher {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    /// The program to start, or `nil` when it is not there.
    private let executable: URL?

    /// - Parameter executable: The program to start. Without one, the
    ///   `hangar-session` that comes inside the app, beside the app's own program.
    init(executable: URL? = Bundle.main.url(forAuxiliaryExecutable: "hangar-session")) {
        self.executable = executable
    }

    /// The app's end of the connection through a program that was started, made of
    /// its ends of the two pipes. What goes wrong with it is said in the app's log,
    /// with the process it is about.
    func transport(to child: SessionChild) -> DescriptorTransport {
        DescriptorTransport(reading: child.reading, writing: child.writing, log: Self.log(to: logger, of: child.pid))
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
        let pipes = try SessionPipes()
        let process = Process()
        let (exits, exited) = AsyncStream.makeStream(of: Void.self)

        process.executableURL = executable
        process.arguments = arguments
        process.environment = Self.environment
        process.standardInput = FileHandle(fileDescriptor: pipes.childInput, closeOnDealloc: false)
        process.standardOutput = FileHandle(fileDescriptor: pipes.childOutput, closeOnDealloc: false)
        process.qualityOfService = .userInitiated

        process.terminationHandler = { _ in
            exited.finish()
        }

        do {
            try process.run()
        } catch {
            pipes.closeAll()

            throw .spawn(reason: error.localizedDescription)
        }

        // From here on the process alone holds its ends, so that its going away is
        // the end of what the app reads.
        pipes.closeChildEnds()

        let pid = process.processIdentifier

        logger.notice("\(name, privacy: .public) carries the session protocol, process \(pid)")

        // The task holds the process until it ended, which takes its end from the
        // system: no process is left behind as one that nobody waited for.
        let ended = Task {
            for await _ in exits {}

            let end = Self.end(of: process)

            self.log(end, of: pid, for: name)

            return end
        }

        return SessionChild(reading: pipes.fromChild, writing: pipes.toChild, pid: pid, ended: ended)
    }

    /// What the program is started with: the app's environment without what is about
    /// the app's own run, such as the libraries Xcode injects for debugging.
    private static var environment: [String: String] {
        ProcessInfo.processInfo.environment.filter { !ShellEnvironment.isLeftBehind($0.key) }
    }

    /// What the app's end of the connection says, in the app's log, with the process
    /// it is about.
    private static func log(to logger: Logger, of pid: pid_t) -> SessionLog {
        SessionLog { level, line in
            switch level {
            case .notice:
                logger.notice("\(line, privacy: .public) (process \(pid))")

            case .error:
                logger.error("\(line, privacy: .public) (process \(pid))")
            }
        }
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
