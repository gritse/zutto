//
//  Holders.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// The holders of the catalog's sessions, as the agent starts, watches and ends
/// them: each is this agent's own program as `session serve <socket>`, started, on
/// macOS, disclaimed, so that it answers for itself to the system's privacy and keeps
/// what the person granted Zutto Agent after the daemon is gone or replaced.
///
/// What it knows of each socket is one record (`HolderRecord`). A holder that runs
/// is watched for its end (`HolderEndWatch`), one this daemon started and one a
/// daemon before it did, which it adopts; after any end, and after a start that
/// failed, it asks for a look (`whenChanged`), which the reconciler takes
/// (`CatalogReconciler`). What a look asks of it is in `Holders+Looking.swift`, how a
/// holder is watched and ended in `Holders+Ending.swift`.
@MainActor
final class Holders: SessionHolding {
    /// How young a holder or a socket is when a look leaves it alone: one whose
    /// start may be on its way, longer than a start may take.
    nonisolated static let usualGrace = Duration.seconds(15)

    /// The program a holder runs, and its path with every link followed.
    let program: SessionProgram
    let executable: String

    /// Which of the holders listed are this agent's.
    let kinship: any HolderKinship

    /// The sessions' folder, without its last slash.
    let folder: String

    /// What lists the holders in a folder, or says `nil` when the system cannot
    /// tell: the system's, or a test's.
    var scan: @MainActor (String) -> [HolderProcess]? = { folder in
        ProgramProcesses.holders(inside: folder)
    }

    let grace: Duration

    /// How long a holder told to end has before it is killed.
    let endTime: Duration

    var whenChanged: (@MainActor () -> Void)?

    var whenHeard: (@MainActor (String, HolderStatusWatch.Heard) -> Void)?

    /// The watchers of the holders that run and take one, by socket.
    var statusWatches: [String: HolderStatusWatch] = [:]

    /// The holders whose shell ended by itself, with an exit status, as their watcher
    /// heard: after it ran long enough for its session to be closed, or too soon.
    var shellsEndedByThemselves: Set<HolderProcess> = []
    var shellsEndedEarly: Set<HolderProcess> = []

    /// The colors of the Zutto on this Mac, which every watch tells its holder
    /// (`Holders+Watching.swift`): `nil` until a Zutto told them.
    var colors: WindowColors?

    /// The sockets whose watch has not said what its program reports yet.
    var awaitingFirstReport: Set<String> = []

    /// How long an ended holder's watch has to hear the rest, before the look decides
    /// about its session without it.
    var lastWordTime = Duration.seconds(2)

    /// What is known of each socket's holder.
    var records: [String: HolderRecord] = [:]

    /// Whoever waits until no holder told to end is left (`endingEnded`).
    var endingWaiters: [CheckedContinuation<Void, Never>] = []

    let log: SessionLog

    private let spawn: @Sendable (String, HolderShell?) async -> SessionStarter.Outcome

    /// What the holders start in place of the account's shell, for tests.
    private let shellProgram: String?

    /// The folder of the link to `zutto` the holders' shells are told
    /// (`HolderShell.tools`), or `nil`.
    private let tools: String?

    /// What makes the watch for a holder's end: the system's, or a test's.
    let watchEnd: HolderEndWatch.Making

    /// - Parameters:
    ///   - shellProgram: What the holders start in place of the account's shell, for
    ///     tests; `nil` for the account's.
    ///   - tools: The folder of the link to `zutto` the shells are told, or `nil`.
    ///   - kinship: Which of the holders listed are this agent's, made from the
    ///     program's path with every link followed, as the system it runs on says
    ///     (`AgentSystem.kinship`).
    ///   - watchEnd: What makes the watch for a holder's end: the system's, or a
    ///     test's.
    ///   - spawn: What starts a holder on a socket, or `nil` for the program,
    ///     disclaimed (`SessionStarter`); a test hands in its own.
    init(
        program: SessionProgram,
        kinship: (_ executable: String) -> any HolderKinship,
        folder: String,
        grace: Duration = usualGrace,
        endTime: Duration = HolderProcess.endTime,
        shellProgram: String? = nil,
        tools: String? = nil,
        log: SessionLog,
        watchEnd: @escaping HolderEndWatch.Making = HolderEndWatch.system,
        spawn: (@Sendable (String, HolderShell?) async -> SessionStarter.Outcome)? = nil
    ) {
        self.program = program
        self.folder = folder
        self.grace = grace
        self.endTime = endTime
        self.log = log
        self.shellProgram = shellProgram
        self.tools = tools
        self.watchEnd = watchEnd
        self.spawn = spawn ?? { socket, shell in
            await SessionStarter.start(socket: socket, program: program, disclaimed: Platform.sessionsAnswerToAnApp, shell: shell)
        }
        executable = ProgramProcesses.resolved(program.executable)
        self.kinship = kinship(executable)
    }

    func start(socket: String, shell: HolderShell) async -> SessionStarter.Outcome {
        switch records[socket]?.phase {
        case .starting(let task, _):
            return await task.value

        case .running, .ending:
            return .failed(SessionExitStatus.listensAlready, "a holder serves \(socket) already")

        case nil:
            break
        }

        var shell = shell

        if shell.program == nil {
            shell.program = shellProgram
        }

        if shell.tools == nil {
            shell.tools = tools
        }

        let task = Task { [spawn, shell] in
            await spawn(socket, shell)
        }

        records[socket, default: HolderRecord()].phase = .starting(task, endWhenStarted: false)
        forgetShellsEnded(at: socket)

        return landed(await task.value, on: socket)
    }

    func end(socket: String) {
        forgetShellsEnded(at: socket)

        switch records[socket]?.phase {
        case .starting(let task, _):
            records[socket]?.phase = .starting(task, endWhenStarted: true)

        case .running(let watch):
            terminate(watch.holder)

        case .ending, nil:
            break
        }
    }

    /// Waits until no start is under way.
    func startsEnded() async {
        for record in records.values {
            if case .starting(let task, _) = record.phase {
                _ = await task.value
            }
        }
    }

    /// The outcome of a start, once it came: the holder is watched, and ended at
    /// once when its session was closed meanwhile.
    private func landed(_ outcome: SessionStarter.Outcome, on socket: String) -> SessionStarter.Outcome {
        var endsAtOnce = false

        if case .starting(_, let ends)? = records[socket]?.phase {
            endsAtOnce = ends
        }

        records[socket]?.phase = nil

        guard let pid = outcome.pid, let started = ProgramProcesses.started(pid) else {
            log.error("No holder runs on \(socket): status \(outcome.status), \(outcome.message)")
            whenChanged?()

            return outcome
        }

        // This agent's holders take watchers.
        let holder = HolderProcess(pid: pid, socket: socket, started: started, executable: executable, isWatchable: true)

        log.notice("A holder was started on \(socket), process \(pid)")

        if Platform.sessionsAnswerToAnApp, !outcome.disclaimed {
            log.error("The holder on \(socket), process \(pid), does not answer for itself: the system refused it, and its programs lose what was granted once the daemon is gone")
        }

        records[socket, default: HolderRecord()].phase = .running(watch(holder))

        if endsAtOnce {
            terminate(holder)
        } else {
            watchStatus(of: holder)
        }

        return outcome
    }
}
