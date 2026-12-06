//
//  SessionDaemon.swift
//  Hangar
//

import Darwin
import HangarRelay

/// Hangar's daemon: the one process on this Mac that starts the sessions of the tabs,
/// so that they are not the app's. It is Hangar's own program, started with `daemon`
/// by the system (a launch agent the app registers), and stays from login on.
///
/// ```
/// launchd ── com.secfolder.Hangar.daemon
///    └─ Hangar daemon                      listens on <temp>/hangar/daemon
///         └─ Hangar session serve <socket>   one for each tab, answering for itself
///               └─ shell ─ programs
/// ```
///
/// Why it is there (`docs/server-research.md`, section 12.10): a session the app
/// starts belongs to the app for macOS. Force Quit and the Background App Activity
/// switch end it with the app, and once the app has quit, its programs answer for
/// themselves to the system's privacy and lose what Hangar was granted, as reaching
/// the local network. A session the daemon starts is the system's to keep, and is
/// Hangar to it for as long as it runs.
///
/// It does one thing: start a session's process when asked, and say when it listens.
/// It keeps no list of sessions, never ends one and never speaks to one: the app
/// connects to each session's own socket, and ends a session by its process, as it
/// did before there was a daemon. So a daemon that is gone takes nothing with it:
/// its sessions run on, and the app starts the next ones itself until it is back.
///
/// What it starts is always Hangar's own program, at the path it had when it
/// started: a request names a socket and nothing else. After an update of the app
/// that path leads to the new program, also while this process still runs the old.
///
/// It never exits with 0: the system starts it again after any end it did not ask
/// for itself.
///
/// How it serves is in `SessionDaemon+Serving.swift`, and how it answers one
/// connection in `SessionDaemon+Answering.swift`.
enum SessionDaemon {
    /// What the daemon exits with. None is 0.
    nonisolated enum Status {
        /// A daemon listens on the socket already.
        static let socketTaken = EX_CANTCREAT

        /// The socket could not be listened on for another reason.
        static let cannotListen = EX_UNAVAILABLE

        /// It was asked to start again.
        static let restartAsked = EX_TEMPFAIL

        /// It was told to end, with SIGTERM: by the system when the person turns
        /// Hangar's background activity off or the agent is unregistered, and at
        /// logout.
        static let terminated = 128 + SIGTERM
    }

    /// Becomes the daemon: listens on the socket and serves until it is told to end
    /// or to start again.
    ///
    /// It changes the whole process it is called in: the folder it is in, and what
    /// signals do. So it is for Hangar's program in its `daemon` mode alone.
    ///
    /// - Parameters:
    ///   - path: The absolute path of the socket to listen on.
    ///   - program: The program a session is started from.
    ///   - build: Which build this process runs, read when it started.
    /// - Returns: The status to exit with.
    static func run(socket path: String, program: SessionProgram, build: ProgramBuild?, log: SessionLog) async -> Int32 {
        // It holds no folder, as a session holds none.
        chdir("/")

        // Writing to whoever asked and is gone must not end it, and a hangup ends
        // nothing. Its sessions are its children, and nobody asks about their end:
        // with the signal for it ignored, the system keeps nothing of one that ended.
        signal(SIGPIPE, SIG_IGN)
        signal(SIGHUP, SIG_IGN)
        signal(SIGCHLD, SIG_IGN)

        // Ignored and watched: what they do is decided where it serves. A session
        // gets each of them back as a new program has it (`SessionStarter`).
        signal(SIGTERM, SIG_IGN)
        signal(SIGUSR1, SIG_IGN)

        let signals = await SignalStream.of([SIGTERM, SIGUSR1])
        let listener: SessionListener

        switch listen(on: path, log: log) {
        case .success(let listening):
            listener = listening

        case .failure(let failure):
            return failure.status
        }

        let disclaims = program.answersForItself && Platform.makesSessionsAnswerForThemselves
        let hello = DaemonReply.hello(build: build, pid: getpid(), executable: program.executable, disclaims: disclaims)

        log.notice("The daemon listens on \(path): process \(getpid()), build \(build?.text ?? "unknown"), sessions from \(program.executable)")

        if !disclaims {
            log.error("This system cannot start a session that answers for itself: sessions keep Hangar's permissions only while the daemon runs")
        }

        return await serve(listener: listener, signals: signals, hello: hello, log: log) { socket in
            await SessionStarter.start(socket: socket, program: program)
        }
    }

    /// Why the daemon cannot listen, as the status it exits with.
    nonisolated struct CannotListen: Error, Equatable {
        let status: Int32
    }

    /// Listens on the daemon's socket, or says with which status the daemon ends.
    static func listen(on path: String, log: SessionLog) -> Result<SessionListener, CannotListen> {
        do throws(SessionSocketError) {
            return .success(try SessionListener(path: path, log: log))
        } catch .inUse {
            log.notice("A daemon listens on \(path) already, and is left as it is")

            return .failure(CannotListen(status: Status.socketTaken))
        } catch {
            log.error("The daemon cannot listen on \(path): \(error.message)")

            return .failure(CannotListen(status: Status.cannotListen))
        }
    }
}
