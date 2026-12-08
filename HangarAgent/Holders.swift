//
//  Holders.swift
//  Hangar Agent
//

import Darwin
import HangarRelay

/// The holders of the catalog's sessions, as the agent starts, watches and ends
/// them: each is this agent's own program as `session serve <socket>`, started
/// disclaimed, so that it answers for itself to the system's privacy and keeps what
/// the person granted Hangar Agent after the daemon is gone or replaced.
///
/// Each holder that runs is watched for its end (`HolderWatch`), those this daemon
/// started and those a daemon before it did, which it adopts; after any end, and at
/// every `look`, the reconciler puts the catalog right (`CatalogReconciler`). A
/// holder is ended with SIGTERM, which ends its shell too, and is killed when it is
/// still there after as long as a shell has (`HolderProcess.endTime`); its socket's
/// file goes once it is gone.
@MainActor
final class Holders: SessionHolding {
    /// How young a holder or a socket is when a look leaves it alone: one whose
    /// start may be on its way, longer than a start may take.
    nonisolated static let usualGrace = Duration.seconds(15)

    /// The program a holder runs.
    let program: SessionProgram

    /// The sessions' folder, without its last slash.
    let folder: String

    let grace: Duration

    /// The sockets whose holders are being started.
    private(set) var starting: Set<String> = []

    /// The holders that are watched, by their socket.
    private var watched: [String: HolderWatch] = [:]

    /// The sockets whose holder is to be ended once it was started.
    private var endWhenStarted: Set<String> = []

    /// The holders that were told to end, whose socket goes with them.
    private var ending: Set<HolderProcess> = []

    /// The last holders seen to end, which the system may list for a moment more.
    private var gone: [HolderProcess] = []

    private var reconciler: CatalogReconciler?
    private let log: SessionLog

    /// How many ended holders are kept in `gone`.
    private static let goneLength = 64

    init(program: SessionProgram, folder: String, grace: Duration = usualGrace, log: SessionLog) {
        self.program = program
        self.folder = folder
        self.grace = grace
        self.log = log
    }

    func start(socket: String) async -> SessionStarter.Outcome {
        starting.insert(socket)

        let outcome = await SessionStarter.start(socket: socket, program: program, disclaimed: true)

        starting.remove(socket)

        let endsAtOnce = endWhenStarted.remove(socket) != nil

        if let pid = outcome.pid {
            log.notice("A holder was started on \(socket), process \(pid)")

            if let started = ProgramProcesses.started(pid) {
                let holder = HolderProcess(pid: pid, socket: socket, started: started)

                watch(holder)

                if endsAtOnce {
                    terminate(holder)
                }
            } else {
                look()
            }
        } else {
            log.error("No holder could be started on \(socket): status \(outcome.status), \(outcome.message)")
        }

        return outcome
    }

    func end(socket: String) {
        if starting.contains(socket) {
            endWhenStarted.insert(socket)

            return
        }

        if let holder = watched[socket]?.holder {
            terminate(holder)
        }
    }

    func keep(_ keeper: CatalogKeeper) {
        reconciler = CatalogReconciler(keeper: keeper, holders: self, log: log)
        look()
    }

    func look() {
        reconciler?.run()
    }

    /// The holders that run in the sessions' folder: this user's processes of the
    /// agent's program as `session serve`, but those seen to end.
    func found() -> [HolderProcess] {
        ProgramProcesses.holders(of: program).filter { holder in
            SessionSocket.folder(of: holder.socket) == folder && !gone.contains(holder)
        }
    }

    /// Watches a holder a daemon before this one started.
    func adopt(_ holder: HolderProcess) {
        guard watched[holder.socket]?.holder != holder else {
            return
        }

        log.notice("The holder of \(holder.socket), process \(holder.pid), is adopted")
        watch(holder)
    }

    /// Tells a holder to end, and kills it when it is still there after as long as
    /// a shell has. Its socket's file goes once it is gone.
    func terminate(_ holder: HolderProcess) {
        if watched[holder.socket]?.holder != holder {
            watch(holder)
        }

        ending.insert(holder)
        kill(holder.pid, SIGTERM)

        Task { [weak self] in
            try? await Task.sleep(for: HolderProcess.endTime)

            guard ProgramProcesses.started(holder.pid) == holder.started else {
                return
            }

            self?.log.error("The holder of \(holder.socket), process \(holder.pid), did not end in time, and is killed")
            kill(holder.pid, SIGKILL)
        }
    }

    private func watch(_ holder: HolderProcess) {
        watched[holder.socket]?.cancel()
        watched[holder.socket] = HolderWatch(holder) { [weak self] ended in
            self?.holderEnded(ended)
        }
    }

    private func holderEnded(_ holder: HolderProcess) {
        if watched[holder.socket]?.holder == holder {
            watched[holder.socket] = nil
        }

        gone.append(holder)

        if gone.count > Self.goneLength {
            gone.removeFirst()
        }

        log.notice("The holder of \(holder.socket), process \(holder.pid), ended")

        if ending.remove(holder) != nil, watched[holder.socket] == nil, !starting.contains(holder.socket) {
            unlink(holder.socket)
        }

        look()
    }
}
