//
//  AgentStart.swift
//  Zutto
//

import Foundation

/// `zutto-session connect` on Linux, where nothing starts the agent but a connection:
/// it starts the daemon first when nobody keeps the catalog, and then passes bytes
/// between its standard input and output and the agent's socket, as `connect` does
/// everywhere (`AgentBridge`).
///
/// ```
/// ssh … zutto-session connect
///         │  lock free?  ──yes──►  zutto-session daemon --ready-fd N   (its own session, the
///         │                         null device on its standard three, nothing else inherited)
///         │                         waits for its line: serving | kept | nothing
///         └─ the agent's socket (AgentBridge), bytes both ways
/// ```
///
/// The daemon decides for itself whether it keeps the catalog, as on a Mac: with the
/// lock free it opens the catalog, and with the lock held it asks the keeper and takes
/// over or leaves. `connect` only decides whether to start one, from values
/// (`step(lockIsHeld:)`, `then(after:lockIsHeld:)`). Two at once start two daemons:
/// one keeps the catalog, the other leaves.
///
/// Nothing but a connection starts the agent there: a daemon that ended, also one that
/// ended with a status that is not 0, is started again by the next `connect`.
public nonisolated enum AgentStart {
    /// What `connect` does first.
    enum Step: Equatable {
        /// Nobody keeps the catalog: a daemon is started, and waited for.
        case startTheAgent

        /// The catalog is kept: its socket is reached at once.
        case reach
    }

    /// What `connect` does after it started a daemon.
    enum Then: Equatable {
        /// Reaches the agent's socket.
        case reach

        /// Ends with no agent, saying why.
        case fail(String)
    }

    /// What `connect` says, after its name, before why it could not start its agent.
    public static let notStarted = "\(AgentBridge.itsAgent) could not be started"

    /// Why the agent could not be started, of the line `connect` said last: what
    /// follows its name and `notStarted`, or what follows its name, or the line as
    /// it is.
    public static func why(in line: String, name: String) -> String {
        var why = Substring(line)

        for prefix in [name + ": ", notStarted + ": "] where why.hasPrefix(prefix) {
            why = why.dropFirst(prefix.count)
        }

        return String(why)
    }

    /// How long a daemon has to say whether it serves the catalog. It opens the
    /// catalog in a moment; asking another keeper may take a few seconds.
    public static let usualWait = Duration.seconds(10)

    /// Whether a daemon is started first.
    static func step(lockIsHeld: Bool) -> Step {
        lockIsHeld ? .reach : .startTheAgent
    }

    /// What comes after the daemon said what it said, or nothing. A daemon that
    /// serves the catalog, or found another that keeps it, is reached through its
    /// socket; so is one that said nothing while the lock is held now, as by a daemon
    /// another `connect` started at the same moment, which `AgentBridge` waits for.
    static func then(after said: SessionStarter.Said, lockIsHeld: Bool) -> Then {
        let why: String

        switch said {
        case .line(let line):
            switch AgentReadiness(line: line) {
            case .serving, .kept:
                return .reach

            case .failed(let reason):
                why = reason

            case nil:
                why = "what it said cannot be read"
            }

        case .nothing:
            why = "it ended before it served its catalog; the system's log says why"

        case .nothingInTime:
            why = "it did not serve its catalog in time"
        }

        return lockIsHeld ? .reach : .fail(why)
    }

    /// Reaches the agent of these places, started first when nobody keeps its
    /// catalog.
    ///
    /// - Parameters:
    ///   - places: Where the agent is.
    ///   - program: The file a daemon is started from (`Platform.programToStart`).
    ///   - calledAs: What the daemon's command line has first: the program's path.
    ///   - name: What the program calls itself in what it prints.
    /// - Returns: The status to exit with: `AgentBridge`'s, and 69 when the agent
    ///   could not be started.
    public static func connect(
        _ places: LinuxAgentPlaces,
        startingFrom program: String,
        calledAs: String,
        name: String,
        wait: Duration = usualWait,
        log: SessionLog
    ) async -> Int32 {
        // Started by hand with a terminal on its streams, it says how it is started,
        // and starts nothing.
        guard isatty(STDIN_FILENO) == 0, isatty(STDOUT_FILENO) == 0 else {
            SessionProcess.say(AgentBridge.usage(of: name))

            return SessionExitStatus.usage
        }

        if let refusal = places.prepareSocketFolder() {
            SessionProcess.say("\(name): its agent's folder cannot be used: \(refusal)\n")

            return SessionExitStatus.systemFailure
        }

        if step(lockIsHeld: AgentBridge.isHeld(places.lock)) == .startTheAgent {
            let said = await startDaemon(program, calledAs: calledAs, within: wait)

            if case .fail(let why) = then(after: said, lockIsHeld: AgentBridge.isHeld(places.lock)) {
                log.error("The agent could not be started: \(why)")
                SessionProcess.say("\(name): \(notStarted): \(why)\n")

                return AgentBridge.noAgent
            }
        }

        return await AgentBridge.connect(to: places.agentSocket, lock: places.lock, name: name, agent: AgentBridge.itsAgent, log: log)
    }

    /// The signals the daemon gets back as a new program has them. The hangup is
    /// not among them: it stays ignored until the daemon ignores it itself.
    private static let signalsAtDefault = [SIGINT, SIGQUIT, SIGTERM, SIGPIPE, SIGCHLD, SIGUSR1]

    /// Starts `daemon --ready-fd N`, cut loose from this process as a session is,
    /// and reads what it says.
    private static func startDaemon(_ program: String, calledAs: String, within wait: Duration) async -> SessionStarter.Said {
        // Inherited by the daemon as it is, also through its start.
        signal(SIGHUP, SIG_IGN)

        // Nobody here asks about the daemon's end: with the signal for it ignored,
        // the system keeps nothing of a daemon that ends while `connect` runs, as
        // one that finds the catalog kept does at once. The daemon gets it back at
        // its default (`signalsAtDefault`).
        signal(SIGCHLD, SIG_IGN)

        guard let (reading, writing) = SessionStarter.pipeAboveTheStandardThree() else {
            return .nothing
        }

        let spawned = Platform.spawnSession(
            program,
            arguments: [calledAs, DaemonProgram.daemonWord, DaemonProgram.readyOption, String(writing)],
            keeping: writing,
            signalsAtDefault: signalsAtDefault,
            disclaimed: false
        )

        // The daemon alone holds the end it writes to: when it is gone, the pipe ends.
        close(writing)

        guard case .success = spawned else {
            close(reading)

            return .nothing
        }

        return await SessionStarter.firstLine(from: reading, within: wait)
    }
}
