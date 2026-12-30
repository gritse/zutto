//
//  SessionDaemon.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Zutto's daemon on this Mac: the one process of a copy of Zutto Agent that starts
/// the sessions of the tabs, so that they are not the app's. It is Zutto Agent's
/// program, started with `daemon` by the system as a launch agent the app bootstraps
/// for that copy (`~/Library/Application Support/Zutto/Agents/<build>/`).
///
/// ```
/// launchd ── com.secfolder.Zutto.agent.<build>
///    └─ Zutto Agent daemon                      listens on <temp>/zutto/daemon-<build>
///         │                                       and on <temp>/zutto/agent
///         └─ Zutto Agent session serve <socket>   one for each tab
///               └─ shell ─ programs
/// ```
///
/// Why it is there: a session the app starts belongs to the app for macOS. Force Quit
/// and the Background App Activity switch end it with the app, and its programs ask
/// the system's privacy as the app, whose program an update replaces. A session the
/// daemon starts is the system's to keep, and its programs answer to the system's
/// privacy as Zutto Agent: each session is started disclaimed, as the process that
/// answers for itself, so that what runs in it keeps what the person granted after
/// the daemon is gone, from a copy that stays where it is for as long as any of its
/// sessions runs.
///
/// On its per-build socket it says who it is (`hello`) and how many sessions run from
/// its copy (`sessions`): the processes that run its program as a session, also those
/// a daemon of the copy started before it. `start`, which an app before the catalog
/// asked, is answered with a refusal (`DaemonReply.startRefusedStatus`): its sessions are the
/// catalog's, started when a Zutto asks for one on the agent's socket, and an older
/// app asks its own copy's daemon only. The app connects to each session's own socket.
/// So a daemon that is gone takes nothing with it: its sessions run on.
///
/// It also keeps the catalog of the build's workspaces and sessions (0.6), when it
/// can take the catalog's lock, and serves it on the agent's socket beside its own
/// (`DaemonCatalog`). Then the sessions it starts are the catalog's: each has its
/// session in the catalog before its holder starts, is started disclaimed, and is
/// watched for its end, also one a daemon before it started, and the catalog and
/// the holders that run are kept in step (`Holders`, `CatalogReconciler`). When
/// another agent holds the lock, it has it hand the catalog over if it is newer
/// (`CatalogHandover`), and otherwise leaves at once, with 0; once it handed the
/// catalog over itself, it ends with 0 too (`DaemonCatalog+Retiring.swift`). It
/// never exits with 0 otherwise, so that the system starts it again after any end
/// it did not ask for itself (on Linux, where `zutto-session` is the agent, the next
/// `connect` does, whatever it exited with).
///
/// How it listens and what it exits with are in `SessionDaemon+Listening.swift`,
/// how it serves in `SessionDaemon+Serving.swift`, and how it answers one
/// connection on its per-build socket in `SessionDaemon+Answering.swift`.
@MainActor
enum SessionDaemon {
    /// Becomes the daemon: listens on the socket and serves until it is told to end.
    ///
    /// It changes the whole process it is called in: the folder it is in, and what
    /// signals do. So it is for Zutto Agent's program in its `daemon` mode alone.
    ///
    /// - Parameters:
    ///   - path: The absolute path of the socket to listen on.
    ///   - program: The program a session is started from.
    ///   - build: Which build of Zutto Agent this process runs.
    ///   - catalog: Where the catalog it keeps is, or `nil` for a daemon that keeps
    ///     none. Its socket is beside the daemon's (`AgentSocket`).
    ///   - order: Where this copy stands against another that keeps the catalog,
    ///     which `hello` on the agent's socket says, or `nil` when its build number
    ///     cannot be read.
    ///   - executable: Where its program is, as its `hello` says it, or `nil` for
    ///     the program a session is started from.
    ///   - links: What it points at its program once it keeps the catalog
    ///     (`KeeperLinks`): on a Mac the stable link and the launch agent that
    ///     starts its copy at login; none for a daemon on a socket of its own.
    ///   - kinship: Which of the holders listed are this agent's, from the path of
    ///     its program with every link followed (`AgentSystem.kinship`).
    ///   - tools: The folder of the link to `zutto`, the app's tool, which its
    ///     holders' shells are told, or `nil`.
    ///   - holderShell: What its holders start in place of the account's shell, for
    ///     tests; `nil` for the account's.
    ///   - ready: The descriptor it says on whether it serves the catalog, once, for
    ///     the `connect` that started it (`AgentReadiness`), or `nil`.
    ///   - endsWithoutCatalog: Whether it ends, before it listens, when the catalog
    ///     cannot be served, saying why on `ready`: the agent of a Linux machine, which
    ///     nothing else would end, and whose socket would keep the next one from
    ///     listening. On a Mac the system starts the daemon, and it serves its
    ///     per-build socket alone.
    ///   - whenServing: What it does once it serves the catalog, beside serving it.
    ///   - logout: What says whether its sessions end at logout, which it answers
    ///     `hello` with (`LogoutLook`), or `nil`: the agent of a Linux machine alone.
    ///   - sending: What hands messages to phones to the push server.
    /// - Returns: The status to exit with.
    static func run(
        socket path: String,
        program: SessionProgram,
        executable: String? = nil,
        build: ProgramBuild?,
        catalog place: CatalogPlace?,
        order: AgentOrder?,
        links: any KeeperLinks = NoKeeperLinks(),
        kinship: @escaping @Sendable (String) -> any HolderKinship,
        tools: String? = nil,
        holderShell: String? = nil,
        ready: Int32? = nil,
        endsWithoutCatalog: Bool = false,
        whenServing: (@MainActor () async -> Void)? = nil,
        logout: (any LogoutFacts)? = nil,
        sending: any PushSending,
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
        var unserved: String?

        if let place {
            switch await startCatalog(
                place,
                besideDaemon: path,
                program: program,
                executable: executable,
                build: build,
                order: order,
                links: links,
                kinship: kinship,
                tools: tools,
                holderShell: holderShell,
                log: log
            ) {
            case .served(let served):
                served.logout = logout.map { LogoutLook(facts: $0) }
                served.keeper.desk.sending = sending
                catalog = served

            case .unserved(let reason) where endsWithoutCatalog:
                log.error("The daemon ends, as the catalog cannot be served: \(reason)")
                ready.map(AgentReadiness.failed(reason).say(on:))

                return Status.catalogUnavailable

            case .unserved(let reason):
                unserved = reason

            case .exits(let status):
                // Another keeps it: whoever started this one reaches that one.
                if let ready, status == Status.catalogKept {
                    AgentReadiness.kept.say(on: ready)
                } else if let ready {
                    Platform.close(ready)
                }

                return status
            }
        }

        switch listen(on: path, log: log) {
        case .success(let listening):
            listener = listening

        case .failure(let failure):
            catalog?.close()
            ready.map(AgentReadiness.failed("its own socket could not be listened on").say(on:))

            return failure.status
        }

        if let ready {
            let readiness = catalog == nil ? AgentReadiness.failed(unserved ?? "it keeps no catalog") : .serving

            readiness.say(on: ready)
        }

        if catalog != nil, let whenServing {
            Task {
                await whenServing()
            }
        }

        let hello = DaemonReply.hello(build: build, pid: getpid(), executable: executable ?? program.executable)

        // A session is started for the catalog only, asked on the agent's socket:
        // no app of this version asks `start`, and an older app asks its own
        // copy's daemon (0.6).
        let work = DaemonWork(
            start: Self.refusedStart,
            sessions: {
                ProgramProcesses.sessions(of: program).count
            }
        )

        log.notice("The daemon listens on \(path): process \(getpid()), build \(build?.text ?? "unknown"), sessions from \(program.executable)")

        return await serve(listener: listener, signals: signals, hello: hello, log: log, work: work, catalog: catalog)
    }
}
