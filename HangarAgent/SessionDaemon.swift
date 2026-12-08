//
//  SessionDaemon.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

/// Hangar's daemon on this Mac: the one process of a copy of Hangar Agent that starts
/// the sessions of the tabs, so that they are not the app's. It is Hangar Agent's
/// program, started with `daemon` by the system as a launch agent the app bootstraps
/// for that copy (`~/Library/Application Support/Hangar/Agents/<build>/`).
///
/// ```
/// launchd ── com.secfolder.Hangar.agent.<build>
///    └─ Hangar Agent daemon                      listens on <temp>/hangar/daemon-<build>
///         └─ Hangar Agent session serve <socket>   one for each tab
///               └─ shell ─ programs
/// ```
///
/// Why it is there: a session the app starts belongs to the app for macOS. Force Quit
/// and the Background App Activity switch end it with the app, and its programs ask
/// the system's privacy as the app, whose program an update replaces. A session the
/// daemon starts is the system's to keep, and its programs answer to the system's
/// privacy as Hangar Agent, by its launch agent, which is responsible for itself: a
/// copy that stays where it is for as long as any of its sessions runs.
///
/// It does two things: start a session's process when asked, and say when it listens;
/// and say how many sessions run from its copy: the processes that run its program as
/// a session, also those a daemon of the copy started before it. It keeps no list of
/// sessions, never ends one and never speaks to one: the app connects to each
/// session's own socket, and ends a session by its process. So a daemon that is gone
/// takes nothing with it: its sessions run on.
///
/// What it starts is always its own program: a request names a socket and nothing
/// else.
///
/// It also keeps the catalog of the build's sessions (0.6), when it can take the
/// catalog's lock, and serves it on the agent's socket beside its own
/// (`DaemonCatalog`). When another agent holds the lock, it leaves at once.
///
/// It never exits with 0 but then: the system starts it again after any end it did
/// not ask for itself.
///
/// How it serves is in `SessionDaemon+Serving.swift`, and how it answers one
/// connection in `SessionDaemon+Answering.swift`.
@MainActor
enum SessionDaemon {
    /// What the daemon exits with. None is 0 but `catalogKept`.
    nonisolated enum Status {
        /// Another agent keeps the catalog: the system does not start this one
        /// again.
        static let catalogKept = EX_OK

        /// A daemon listens on the socket already.
        static let socketTaken = EX_CANTCREAT

        /// The socket could not be listened on for another reason.
        static let cannotListen = EX_UNAVAILABLE

        /// It does not know its own build, and so not its socket.
        static let noBuild = EX_SOFTWARE

        /// It was told to end, with SIGTERM: by the system when the app boots its
        /// launch agent out, and at logout.
        static let terminated = 128 + SIGTERM
    }

    /// Becomes the daemon: listens on the socket and serves until it is told to end.
    ///
    /// It changes the whole process it is called in: the folder it is in, and what
    /// signals do. So it is for Hangar Agent's program in its `daemon` mode alone.
    ///
    /// - Parameters:
    ///   - path: The absolute path of the socket to listen on.
    ///   - program: The program a session is started from.
    ///   - build: Which build of Hangar Agent this process runs.
    ///   - catalog: Where the catalog it keeps is, or `nil` for a daemon that keeps
    ///     none. Its socket is beside the daemon's (`AgentSocket`).
    ///   - agent: The agent's build number, which `hello` on the agent's socket says.
    /// - Returns: The status to exit with.
    static func run(socket path: String, program: SessionProgram, build: ProgramBuild?, catalog place: CatalogPlace?, agent: Int, log: SessionLog) async -> Int32 {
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
        var catalog: DaemonCatalog?

        if let place {
            let opening = DaemonCatalog.open(place, socket: AgentSocket.path(besideDaemon: path), log: log) { id in
                CatalogReply.hello(build: build, pid: getpid(), executable: program.executable, agent: agent, catalog: id)
            }

            switch opening {
            case .served(let served):
                catalog = served

            case .held:
                return Status.catalogKept

            case .unavailable:
                catalog = nil
            }
        }

        switch listen(on: path, log: log) {
        case .success(let listening):
            listener = listening

        case .failure(let failure):
            return failure.status
        }

        let hello = DaemonReply.hello(build: build, pid: getpid(), executable: program.executable)

        let work = DaemonWork(
            start: { socket in
                await SessionStarter.start(socket: socket, program: program)
            },
            sessions: {
                ProgramProcesses.sessions(of: program).count
            }
        )

        log.notice("The daemon listens on \(path): process \(getpid()), build \(build?.text ?? "unknown"), sessions from \(program.executable)")

        return await serve(listener: listener, signals: signals, hello: hello, log: log, work: work, catalog: catalog)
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
