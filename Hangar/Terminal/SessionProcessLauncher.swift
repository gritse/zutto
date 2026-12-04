//
//  SessionProcessLauncher.swift
//  Hangar
//

import Darwin
import Foundation
import os

/// Starts the session of a tab on the relay with `hangar-session`, and speaks the
/// session protocol to it over the session's Unix socket.
///
/// ```
/// launch ── Process ──► hangar-session start ──► hangar-session serve (stays)
///    │                        exits 0                    │ listens
///    └── connect ──► socket ◄───────────────────────────┘
/// ```
///
/// The session is not the app's child, and outlives the app: nothing here holds its
/// process, waits for its end, or hears of it. The app has its connection, and at the
/// next launch connects again to the session a tab was saved with (`rejoin`).
///
/// Starting takes about a tenth of a second, and a launch with many tabs starts many.
/// So `launch` returns at once, with a client that has no connection yet
/// (`SessionClient`), and the starting goes on in a task: the tab has its view, and can
/// be told things, meanwhile. Whatever goes wrong there is a loss the client tells.
///
/// A socket is connected to on the main actor, here, where the app starts the shells
/// of the tabs whose views run them: no shell is started between the making of a
/// socket and the setting of its flag, and so none holds a session's connection
/// (`SessionSocket.connect`).
final class SessionProcessLauncher: SessionLaunching {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    /// Where `hangar-session` is, or `nil` when the app does not have it.
    private let executable: URL?

    /// Where the sockets are.
    private let sockets: SessionSockets

    /// The build whose folder a new session's socket goes into.
    private let build: SessionBuild

    /// How long a session has to say `hello` once it took a connection.
    private let helloTimeout: Duration

    /// Which process each session is that this launcher connected to, to end it
    /// should its socket's file be gone by then.
    private var marks: [SessionID: SessionProcessMark] = [:]

    /// How long `hangar-session start` has to end. It takes a tenth of a second,
    /// and gives up by itself after five.
    private static let startTimeout = Duration.seconds(10)

    /// - Parameters:
    ///   - executable: The program to start. Without one, the `hangar-session` that
    ///     comes inside the app, beside the app's own program.
    ///   - sockets: Where the sockets are.
    ///   - build: The build new sessions belong to. Without one, this app's, going
    ///     by its bundle identifier.
    ///   - helloTimeout: How long a session has to say `hello`. A test shortens it.
    init(
        executable: URL? = Bundle.main.url(forAuxiliaryExecutable: "hangar-session"),
        sockets: SessionSockets = SessionSockets(),
        build: SessionBuild = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier),
        helloTimeout: Duration = .seconds(10)
    ) {
        self.executable = executable
        self.sockets = sockets
        self.build = build
        self.helloTimeout = helloTimeout
    }

    func launch(for tab: WorkspaceTab.ID) -> LaunchedSession {
        let id = SessionID(build: build, uuid: UUID())
        let client = SessionClient()
        let name = String(describing: tab)

        // The task holds the client until the session is started or could not be.
        Task {
            do throws(SessionLaunchError) {
                guard let pid = try await start(id, connecting: client) else {
                    logger.notice(
                        "The session \(id.name, privacy: .public) of \(name, privacy: .public) was started for a tab that closed meanwhile, and is ended"
                    )

                    return
                }

                logger.notice("The session \(id.name, privacy: .public) of \(name, privacy: .public) was started, process \(pid)")
            } catch {
                logger.error(
                    "The session \(id.name, privacy: .public) of \(name, privacy: .public) could not be started: \(error.message, privacy: .public)"
                )

                // The tab says so, and stays open. It does not run inside the app instead.
                client.lose(.couldNotStart(error))
            }
        }

        return LaunchedSession(id: id, session: client)
    }

    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID) -> any ShellRelaying {
        let client = SessionClient()
        let name = String(describing: tab)
        let path = sockets.path(of: session)

        do throws(SessionSocketError) {
            let pid = try connect(client, to: session)

            logger.notice("The session \(session.name, privacy: .public) of \(name, privacy: .public) was found, process \(pid)")
        } catch .noSession(let code) {
            // What a session that was killed left behind, or a file that is no
            // socket: nobody will listen there.
            if code != ENOENT {
                unlink(path)
            }

            logger.notice("The session \(session.name, privacy: .public) of \(name, privacy: .public) is gone")
            client.lose(.unreachable)
        } catch {
            // Something is there that cannot be connected to. It may be the session,
            // so no new one is started beside it: the tab says what happened.
            logger.error(
                "The session \(session.name, privacy: .public) of \(name, privacy: .public) could not be connected to: \(error.message, privacy: .public)"
            )
            client.lose(.couldNotStart(Self.launchError(for: error)))
        }

        return client
    }

    func end(_ session: SessionID) {
        // By the process this launcher connected to, when it still runs: that works
        // also when the socket's file is gone, which a session that has a window
        // does not notice. Otherwise by whoever listens on the socket now.
        if let mark = marks.removeValue(forKey: session), SessionSocket.endSession(mark) {
            logger.notice("The session \(session.name, privacy: .public) was told to end, process \(mark.pid)")

            return
        }

        if let pid = SessionSocket.endSession(at: sockets.path(of: session)) {
            logger.notice("The session \(session.name, privacy: .public) was told to end, process \(pid)")
        }
    }

    // MARK: Starting and connecting

    /// Has `hangar-session start` start the session, and connects the client to it.
    ///
    /// - Returns: The session's process id, or `nil` when the tab closed while the
    ///   session was being started: that session is ended, and nobody connects to it.
    private func start(_ id: SessionID, connecting client: SessionClient) async throws(SessionLaunchError) -> pid_t? {
        guard let executable else {
            throw .missingExecutable
        }

        let path = sockets.path(of: id)

        guard path.utf8.count <= SessionSocket.maxPathLength else {
            throw .pathTooLong(bytes: path.utf8.count)
        }

        let run: ProcessRun

        do throws(ProcessRunError) {
            run = try await ProcessRunner.result(
                of: executable.path,
                arguments: ["start", path],
                environment: Self.environment,
                timeout: Self.startTimeout
            )
        } catch {
            throw error == .timedOut ? .timedOut : .spawn(reason: error.message)
        }

        guard run.status == EXIT_SUCCESS else {
            let said = String(decoding: run.errors, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)

            throw .startFailed(status: run.status, message: said)
        }

        // The tab closed meanwhile, so its client takes no connection. The session
        // would wait for a window that never comes, half a minute long: it is told
        // to end now.
        guard !client.isClosed else {
            end(id)

            return nil
        }

        do throws(SessionSocketError) {
            return try connect(client, to: id)
        } catch {
            throw Self.launchError(for: error)
        }
    }

    /// Connects to a session's socket, hands the client the connection, and notes
    /// which process the session is.
    ///
    /// - Returns: The process id of the session at the other end, or zero when the
    ///   system does not say.
    private func connect(_ client: SessionClient, to session: SessionID) throws(SessionSocketError) -> pid_t {
        let descriptor = try SessionSocket.connect(to: sockets.path(of: session))
        let mark = SessionSocket.mark(ofTheSessionOn: descriptor)
        let pid = mark?.pid ?? 0

        // The one way duplicating a descriptor fails here is that none is left.
        guard let transport = DescriptorTransport(socket: descriptor, log: Self.log(to: logger, of: pid)) else {
            throw .failed(call: "fcntl", errno: EMFILE)
        }

        marks[session] = mark

        client.connect(transport, helloTimeout: helloTimeout)

        return pid
    }

    /// A failure to connect, as the reason no session could be started or reached.
    private static func launchError(for error: SessionSocketError) -> SessionLaunchError {
        switch error {
        case .pathTooLong(let bytes):
            .pathTooLong(bytes: bytes)

        case .noSession(let code), .failed(_, let code):
            .unreachable(errno: code)

        case .inUse:
            .unreachable(errno: EADDRINUSE)

        case .folderNotOurs, .folderOpenToOthers:
            .unreachable(errno: EACCES)
        }
    }

    /// What `hangar-session start` is started with, and the session with it: the
    /// app's environment without what is about the app's own run, such as the
    /// libraries Xcode injects for debugging. The shell's environment does not come
    /// from here: it travels in the protocol's `start` (`ShellEnvironment`).
    private static var environment: [String: String] {
        ProcessInfo.processInfo.environment.filter { !ShellEnvironment.isLeftBehind($0.key) }
    }

    /// What the app's end of the connection to a session says, in the app's log,
    /// with the process it is about.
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
}
