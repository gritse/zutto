//
//  SessionProcessLauncher.swift
//  Zutto
//

import Darwin
import Foundation
import os
import ZuttoRelay

/// Has the session of a tab on the relay started on this Mac, and speaks the session
/// protocol to it over the session's Unix socket.
///
/// ```
/// launch ── has it started ──► daemon ──► Zutto Agent session serve (stays)
///    │       (`SessionStarting`)                 │ listens
///    └── connect ──► socket ◄────────────────────┘
/// ```
///
/// Who starts the session is not known here (`SessionStarting`): in the app nobody
/// does, as this Mac's sessions are its agent's (`NoSessionStarter`), and a tab of
/// its catalog only connects to its session (`rejoin`). Either way the session
/// outlives the app: nothing here holds its process, waits for its end, or hears of it. The app
/// has its connection, and at the next launch connects again to the session a tab
/// was saved with (`rejoin`), whoever started it and whichever program it is: a
/// session from before there was a daemon is `zutto-session`, and is found and
/// ended the same way.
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
    let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Terminal")

    /// What has a session started that listens on a socket.
    let starter: any SessionStarting

    /// Where the sockets are.
    let sockets: SessionSockets

    /// The build whose folder a new session's socket goes into.
    let build: SessionBuild

    /// How long a session has to say `hello` once it took a connection.
    let helloTimeout: Duration

    /// A session this launcher connected to: which process it is, to end it should
    /// its socket's file be gone by then, and the client that has the connection,
    /// which is told when the session is ended on purpose.
    struct Connected {
        let mark: SessionProcessMark?

        /// Not held: the tab's session holds its client, and lets go of it when the
        /// tab closes.
        weak var client: SessionClient?
    }

    /// The sessions this launcher connected to whose tabs may still be open. One
    /// whose client is gone or was closed is forgotten the next time a session is
    /// started or found, and not sooner: a tab that just closed may still have its
    /// session ended by that process.
    var connected: [SessionID: Connected] = [:]

    /// How many sessions are being started: launches that returned, and whose
    /// session is not started, connected to or given up yet.
    private(set) var launchesUnderWay = 0

    /// - Parameters:
    ///   - starter: What has a session started. Whoever makes the launcher says
    ///     what: nothing is started by default.
    ///   - sockets: Where the sockets are.
    ///   - build: The build new sessions belong to. Without one, this app's, going
    ///     by its bundle identifier.
    ///   - helloTimeout: How long a session has to say `hello`. A test shortens it.
    init(
        starter: any SessionStarting,
        sockets: SessionSockets = SessionSockets(),
        build: SessionBuild = .ofThisApp,
        helloTimeout: Duration = .seconds(10)
    ) {
        self.starter = starter
        self.sockets = sockets
        self.build = build
        self.helloTimeout = helloTimeout
    }

    func launch(for tab: WorkspaceTab.ID) -> LaunchedSession {
        let id = SessionID(build: build, uuid: UUID())
        let client = SessionClient(hello: .thisZutto, isOnThisMac: true)
        let name = String(describing: tab)

        forgetClosedSessions()
        launchesUnderWay += 1

        // The task holds the client until the session is started or could not be.
        Task {
            defer {
                launchesUnderWay -= 1
            }

            do throws(SessionLaunchError) {
                switch try await start(id, connecting: client) {
                case .connected(let pid):
                    logger.notice("The session \(id.name, privacy: .public) of \(name, privacy: .public) was started, process \(pid)")

                case .tabClosedMeanwhile:
                    logger.notice(
                        "The session \(id.name, privacy: .public) of \(name, privacy: .public) was started for a tab that closed meanwhile, and is ended"
                    )

                case .doesNotAnswer:
                    logger.error(
                        "The session \(id.name, privacy: .public) of \(name, privacy: .public) was started and takes no connection"
                    )

                    client.lose(.noAnswer)
                }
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

    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, saying hello: WireHello) -> any ShellRelaying {
        let client = SessionClient(hello: hello, isOnThisMac: true)
        let name = String(describing: tab)

        forgetClosedSessions()

        do throws(SessionSocketError) {
            let pid = try connect(client, to: session)

            logger.notice("The session \(session.name, privacy: .public) of \(name, privacy: .public) was found, process \(pid)")
        } catch .noSession {
            // What a session that was killed left behind, or a file that is no
            // socket, is left where it is: the agent's reconciler removes a socket
            // nobody serves in its sessions' folder, and nothing else does (0.6).
            logger.notice("The session \(session.name, privacy: .public) of \(name, privacy: .public) is gone")
            client.lose(.unreachable)
        } catch .noAnswer {
            // A session is there and takes no connection: stopped, or stuck. It is
            // not gone, and no new one is started beside it.
            logger.error("The session \(session.name, privacy: .public) of \(name, privacy: .public) does not answer")
            client.lose(.noAnswer)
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

    /// Forgets the sessions whose tabs are closed: their clients are gone, or were
    /// let go of.
    private func forgetClosedSessions() {
        connected = connected.filter { $0.value.client?.isClosed == false }
    }

    func end(_ session: SessionID) {
        // By the process this launcher connected to, when it still runs: that works
        // also when the socket's file is gone, which a session that has a window
        // does not notice. Otherwise by whoever listens on the socket now.
        let known = connected.removeValue(forKey: session)

        // What the session then says to its window is what was asked for.
        known?.client?.sessionWasToldToEnd()

        if let mark = known?.mark, SessionSocket.endSession(mark) {
            logger.notice("The session \(session.name, privacy: .public) was told to end, process \(mark.pid)")

            return
        }

        if let pid = SessionSocket.endSession(at: sockets.path(of: session)) {
            logger.notice("The session \(session.name, privacy: .public) was told to end, process \(pid)")
        }
    }
}
