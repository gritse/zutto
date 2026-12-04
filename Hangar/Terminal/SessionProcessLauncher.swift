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
///
/// How a session is started and connected to is in
/// `SessionProcessLauncher+Starting.swift`, which is why what that file uses here is
/// not private.
final class SessionProcessLauncher: SessionLaunching {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Terminal")

    /// Where `hangar-session` is, or `nil` when the app does not have it.
    let executable: URL?

    /// Where the sockets are.
    let sockets: SessionSockets

    /// The build whose folder a new session's socket goes into.
    let build: SessionBuild

    /// How long a session has to say `hello` once it took a connection.
    let helloTimeout: Duration

    /// Which process each session is that this launcher connected to, to end it
    /// should its socket's file be gone by then.
    var marks: [SessionID: SessionProcessMark] = [:]

    /// How long `hangar-session start` has to end. It takes a tenth of a second,
    /// and gives up by itself after five.
    static let startTimeout = Duration.seconds(10)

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
}
