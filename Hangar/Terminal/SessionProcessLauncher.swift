//
//  SessionProcessLauncher.swift
//  Hangar
//

import Foundation
import os

/// Starts a `hangar-session` process for a tab on the relay, and speaks the session
/// protocol to it over the process's standard input and output.
///
/// ```
/// SessionClient ──► DescriptorTransport ──► pipe ──► hangar-session (stdin)
///       ▲                  ▲                              │
///       └── outputs ◄──────┴──────── pipe ◄──── (stdout) ─┘
/// ```
///
/// The process is the app's child, and ends when the app does: when the app quits or
/// crashes, its ends of the pipes close, the process reads the end of its input, ends
/// its shell and exits. Nothing has to be done for that at quitting, and nothing is.
/// It holds because nobody else holds the pipes (`SessionPipes`).
final class SessionProcessLauncher: SessionLaunching {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    /// Where `hangar-session` is, or `nil` when the app does not have it.
    private let executable: URL?

    /// - Parameter executable: The program to start. Without one, the
    ///   `hangar-session` that comes inside the app, beside the app's own program.
    init(executable: URL? = Bundle.main.url(forAuxiliaryExecutable: "hangar-session")) {
        self.executable = executable
    }

    func launch(for tab: WorkspaceTab.ID) throws(SessionLaunchError) -> any ShellRelaying {
        SessionClient(transport: transport(to: try start(["stdio"], for: String(describing: tab))))
    }

    /// The app's end of the connection to a session process, made of its ends of the
    /// two pipes. What goes wrong with it is said in the app's log, with the process
    /// it is about.
    func transport(to child: SessionChild) -> DescriptorTransport {
        DescriptorTransport(reading: child.reading, writing: child.writing, log: Self.log(to: logger, of: child.pid))
    }

    /// Starts the process, and hands back what the app has of it. Nothing is said to
    /// the process yet: whoever speaks to it says hello.
    ///
    /// - Parameters:
    ///   - arguments: What the program is asked to do: `stdio`, or `connect` with a
    ///     session's socket.
    ///   - name: What the log calls whoever the process is for.
    func start(_ arguments: [String], for name: String) throws(SessionLaunchError) -> SessionChild {
        guard let executable else {
            throw .missingExecutable
        }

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

        logger.notice("The session of \(name, privacy: .public) runs in hangar-session, process \(pid)")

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

    /// What a session process is started with: the app's environment without what is
    /// about the app's own run, such as the libraries Xcode injects for debugging. The
    /// shell's environment does not come from here: it travels in the protocol's
    /// `start` (`ShellEnvironment`).
    private static var environment: [String: String] {
        ProcessInfo.processInfo.environment.filter { !ShellEnvironment.isLeftBehind($0.key) }
    }

    /// What the app's end of the connection to a session process says, in the app's
    /// log, with the process it is about.
    private static func log(to logger: Logger, of pid: pid_t) -> SessionLog {
        SessionLog { level, line in
            switch level {
            case .notice:
                logger.notice("\(line, privacy: .public) (session process \(pid))")

            case .error:
                logger.error("\(line, privacy: .public) (session process \(pid))")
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

    /// Says in the log how a session process ended. One that ends with success went
    /// as it should: its window let go, or the app is going. Anything else is why a
    /// tab lost its session.
    private func log(_ end: SessionChildEnd, of pid: pid_t, for name: String) {
        switch end {
        case .exited(EXIT_SUCCESS):
            logger.notice("The session process \(pid) of \(name, privacy: .public) ended, with status 0")

        case .exited(let status):
            logger.error("The session process \(pid) of \(name, privacy: .public) ended, with status \(status)")

        case .signalled(let signal):
            logger.error("The session process \(pid) of \(name, privacy: .public) was ended by signal \(signal)")
        }
    }
}
