//
//  AgentStart.swift
//  Zutto
//

import Foundation

/// `zutto-session connect` on Linux, where nothing starts the agent but a connection:
/// it starts the daemon first when nobody keeps the catalog, or when the agent that
/// keeps it comes before this program (`AgentOrder`), as after the person installed a
/// newer `zutto-session`, and then passes bytes between its standard input and output
/// and the agent's socket, as `connect` does everywhere (`AgentBridge`).
///
/// ```
/// ssh … zutto-session connect
///         │  lock free?  ──yes──►  zutto-session daemon --ready-fd N   (its own session, the
///         │                         null device on its standard three, nothing else inherited)
///         │                         waits for its line: serving | kept | nothing
///         │  lock held: the keeper's hello (KeeperHello)
///         │     older than this program?  ──yes──►  the same daemon, which has the catalog
///         │                                          handed over, waited for longer
///         └─ the agent's socket (AgentBridge), bytes both ways
/// ```
///
/// The daemon decides for itself whether it keeps the catalog, as on a Mac: with the
/// lock free it opens the catalog, and with the lock held it asks the keeper and takes
/// over or leaves. `connect` only decides whether to start one, from values
/// (`step(lockIsHeld:keeper:own:)`, `then(after:lockIsHeld:)`). Two at once start two
/// daemons: one keeps the catalog, the other leaves. A keeper that does not say its
/// order, or does not answer, is reached as it is, as is one when this program's own
/// order cannot be read.
///
/// Nothing but a connection starts the agent there: a daemon that ended, also one that
/// ended with a status that is not 0, is started again by the next `connect`.
public nonisolated enum AgentStart {
    /// What `connect` does first.
    enum Step: Equatable {
        /// Nobody keeps the catalog: a daemon is started, and waited for.
        case startTheAgent

        /// The catalog is kept by an agent that comes before this program: a daemon
        /// is started, which has the catalog handed over, and waited for as long as
        /// a hand-over may take.
        case handOver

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

    /// How long a daemon that has the catalog handed over has to say that it serves
    /// it: the keeper answers what is under way and ends first.
    public static let handOverWait = Duration.seconds(40)

    /// How long the keeper has to say who it is.
    public static let keeperWait = Duration.seconds(3)

    /// Whether a daemon is started first.
    ///
    /// - Parameters:
    ///   - lockIsHeld: Whether an agent keeps the catalog.
    ///   - keeper: What the keeper said of itself, or `nil` when it was not asked.
    ///   - own: This program's place in the order, or `nil` when it cannot be read.
    static func step(lockIsHeld: Bool, keeper: KeeperHello.Answer? = nil, own: AgentOrder? = nil) -> Step {
        guard lockIsHeld else {
            return .startTheAgent
        }

        guard let own, case .order(let theirs)? = keeper, theirs < own else {
            return .reach
        }

        return .handOver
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
    /// catalog, or when the one that keeps it comes before this program.
    ///
    /// - Parameters:
    ///   - places: Where the agent is.
    ///   - program: The file a daemon is started from (`Platform.programToStart`).
    ///   - calledAs: What the daemon's command line has first: the program's path.
    ///   - name: What the program calls itself in what it prints.
    ///   - order: This program's place in the order, or `nil` when it cannot be
    ///     read: it then never starts a daemon while another keeps the catalog.
    /// - Returns: The status to exit with: `AgentBridge`'s, and 69 when the agent
    ///   could not be started.
    public static func connect(
        _ places: LinuxAgentPlaces,
        startingFrom program: String,
        calledAs: String,
        name: String,
        order: AgentOrder?,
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

        let isHeld = AgentBridge.isHeld(places.lock)
        let keeper = isHeld && order != nil ? await KeeperHello.ask(places.agentSocket, within: keeperWait) : nil
        let step = step(lockIsHeld: isHeld, keeper: keeper, own: order)

        if step != .reach {
            if step == .handOver, case .order(let theirs)? = keeper, let order {
                log.notice("The agent that keeps the catalog (\(theirs)) comes before this program (\(order)): a newer one is started")
            }

            let said = await startDaemon(program, calledAs: calledAs, within: step == .handOver ? handOverWait : wait)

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
