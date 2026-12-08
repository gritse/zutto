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
///         │                                       and on <temp>/hangar/agent
///         └─ Hangar Agent session serve <socket>   one for each tab
///               └─ shell ─ programs
/// ```
///
/// Why it is there: a session the app starts belongs to the app for macOS. Force Quit
/// and the Background App Activity switch end it with the app, and its programs ask
/// the system's privacy as the app, whose program an update replaces. A session the
/// daemon starts is the system's to keep, and its programs answer to the system's
/// privacy as Hangar Agent: each session is started disclaimed, as the process that
/// answers for itself, so that what runs in it keeps what the person granted after
/// the daemon is gone, from a copy that stays where it is for as long as any of its
/// sessions runs.
///
/// On its per-build socket it does two things: start a session's process when asked,
/// and say when it listens; and say how many sessions run from its copy: the
/// processes that run its program as a session, also those a daemon of the copy
/// started before it. What it starts is always its own program: a request names a
/// socket and nothing else. The app connects to each session's own socket, and ends
/// a session by its process. So a daemon that is gone takes nothing with it: its
/// sessions run on.
///
/// It also keeps the catalog of the build's workspaces and sessions (0.6), when it
/// can take the catalog's lock, and serves it on the agent's socket beside its own
/// (`DaemonCatalog`). Then the sessions it starts are the catalog's: each has its
/// session in the catalog before its holder starts, is started disclaimed, and is
/// watched for its end, also one a daemon before it started, and the catalog and
/// the holders that run are kept in step (`Holders`, `CatalogReconciler`); a session
/// its per-build socket's `start` asks for is in it without a workspace. When
/// another agent holds the lock, it has it hand the catalog over if it is newer
/// (`CatalogHandover`), and otherwise leaves at once, with 0; once it handed the
/// catalog over itself, it ends with 0 too (`DaemonCatalog+Retiring.swift`). It
/// never exits with 0 otherwise, so that the system starts it again after any end
/// it did not ask for itself.
///
/// How it listens and what it exits with are in `SessionDaemon+Listening.swift`,
/// how it serves in `SessionDaemon+Serving.swift`, and how it answers one
/// connection on its per-build socket in `SessionDaemon+Answering.swift`.
@MainActor
enum SessionDaemon {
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
    ///   - order: Where this copy stands against another that keeps the catalog,
    ///     which `hello` on the agent's socket says, or `nil` when its build number
    ///     cannot be read.
    ///   - link: The stable link (`StableLink`) it points at its program once it
    ///     keeps the catalog, or `nil` for none: a daemon on a socket of its own.
    /// - Returns: The status to exit with.
    static func run(
        socket path: String,
        program: SessionProgram,
        build: ProgramBuild?,
        catalog place: CatalogPlace?,
        order: AgentOrder?,
        link: String? = nil,
        log: SessionLog
    ) async -> Int32 {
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
        var refusesStarts = false

        if let place {
            // `open` names the catalog in it.
            let hello = CatalogReply.hello(build: build, pid: getpid(), executable: program.executable, order: order, catalog: "")

            let socket = AgentSocket.path(besideDaemon: path)
            let holders = Holders(program: program, folder: SessionSocket.folder(of: socket), log: log)

            switch await openTakingOver(place, socket: socket, hello: hello, holding: holders, order: order, log: log) {
            case .served(let served):
                served.reconcile(with: holders)
                catalog = served

                if let link {
                    point(link, at: program.executable, log: log)
                }

            case .held:
                return Status.catalogKept

            case .notTakenOver:
                // Not 0: the system starts it again a little later, to try again.
                return Status.notTakenOver

            case .unavailable:
                // A holder it started would be none of the catalog's, which a
                // later daemon that can read it would end.
                refusesStarts = true
            }
        }

        switch listen(on: path, log: log) {
        case .success(let listening):
            listener = listening

        case .failure(let failure):
            catalog?.close()

            return failure.status
        }

        let hello = DaemonReply.hello(build: build, pid: getpid(), executable: program.executable)

        let served = catalog
        let refuses = refusesStarts

        // A session it starts answers for itself to the system's privacy, so that it
        // keeps what the person granted the agent after the daemon is gone.
        let work = DaemonWork(
            start: { socket in
                if let served {
                    return await served.startUnfiled(socket: socket)
                }

                if refuses {
                    return .failed(SessionExitStatus.noSession, "the catalog cannot be kept, and a session that it would not have is not started")
                }

                return await SessionStarter.start(socket: socket, program: program, disclaimed: true)
            },
            sessions: {
                ProgramProcesses.sessions(of: program).count
            }
        )

        log.notice("The daemon listens on \(path): process \(getpid()), build \(build?.text ?? "unknown"), sessions from \(program.executable)")

        return await serve(listener: listener, signals: signals, hello: hello, log: log, work: work, catalog: catalog)
    }

    /// Points the stable link at its program: whoever keeps the catalog is reached
    /// through it. One that cannot be pointed is said in the log, and serves all
    /// the same.
    private static func point(_ link: String, at program: String, log: SessionLog) {
        do throws(StableLink.Failure) {
            try StableLink.point(link, at: program)
        } catch {
            log.error("The link \(link) could not be pointed at \(program): \(error.message)")
        }
    }
}
