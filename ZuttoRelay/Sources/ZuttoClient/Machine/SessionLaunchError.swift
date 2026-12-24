//
//  SessionLaunchError.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

/// Why no session could be started for a tab, or reached once it was.
public nonisolated enum SessionLaunchError: Error, Equatable {
    /// Zutto does not know where its own program is, which is what a session on
    /// this Mac is started from. For a program that carries the protocol
    /// (`SessionBridgeLauncher`): no program was named.
    case missingExecutable

    /// The path of the session's socket has this many bytes, more than an address
    /// holds, which is the limit: the user's temporary folder is unusually deep.
    case pathTooLong(bytes: Int, limit: Int)

    /// The program could not be started, for this reason.
    case spawn(reason: String)

    /// Starting the session ended with this status, and this was said: by the
    /// daemon, or by the session's program when the app ran it itself
    /// (`SessionExitStatus`).
    case startFailed(status: Int32, message: String)

    /// The session's program did not end its start in time, and was ended.
    case timedOut

    /// The session was started and could not be connected to, with the system's
    /// `errno`.
    case unreachable(errno: Int32)

    /// The pipes to a program that carries the protocol could not be made, with the
    /// system's `errno` (`SessionBridgeLauncher`).
    case pipes(errno: Int32)

    /// The machine a session is on was not reached: `ssh` itself failed, was ended,
    /// or did not come back in time.
    ///
    /// - Parameter reason: What `ssh` said last, on one line, or nothing when it
    ///   said nothing.
    case hostNotReached(reason: String)

    /// `zutto-session` on the machine ended this command with a status that says
    /// it failed.
    case remoteFailed(command: String, status: Int32)

    /// The machine's `sshd` refused one more session on the shared connection: it
    /// takes only so many (`MaxSessions`). The connection is as good as it was.
    case sessionsRefused

    /// The machine of this kind was reached, and has no agent's program that can be
    /// run: on a Mac no link to an agent of this build kind (Zutto is not installed
    /// there, was never opened there, or background sessions are switched off), on
    /// Linux no `zutto-session` where it is looked for, or one that cannot be run
    /// there (`RemoteStatus.cannotRunTheProgram`).
    case agentMissing(RemoteMachineKind)

    /// The agent's program on the machine of this kind is older than this app needs:
    /// it does not know the word (64).
    case agentTooOld(RemoteMachineKind)

    /// The way to the machine waits for the person, and nothing else mends it: as an
    /// app that speaks SSH itself has it when the machine's host key is not confirmed
    /// yet or is another than the kept one, when the machine does not take the app's
    /// key, or when the two have no way of SSH in common.
    /// Asking again changes nothing until the person did something, and a machine may
    /// ban whoever keeps offering a key it refuses: so it is never tried again by
    /// itself (`CatalogTrouble.needsThePerson`, `CatalogRetry`), and the machine
    /// counts as not reached. The person's own try is a try as any other. Whoever
    /// fills `MachineConnection` decides what waits for the person, and says it for
    /// as long as it does. The Mac's `ssh` never says it: what it has to ask, it asks
    /// the person itself.
    ///
    /// - Parameter reason: What it waits for, as a word or a short line. It goes to
    ///   the log in the open and into the catalog's state: whoever makes it puts no
    ///   host, user or key in it. What the person reads, with those names, is the
    ///   app's to word.
    case needsThePerson(reason: String)

    /// Whether the failure is one of reaching a session on another machine, or of
    /// the program there. Trying again can help with those: the machine comes back,
    /// the person logs in, confirms its key, or copies the program there.
    public var isAboutAnotherMachine: Bool {
        switch self {
        case .hostNotReached, .remoteFailed, .sessionsRefused, .agentMissing, .agentTooOld, .needsThePerson: true
        case .missingExecutable, .pathTooLong, .spawn, .startFailed, .timedOut, .unreachable, .pipes: false
        }
    }

    /// The failure in words, for the log. What the tab says to the person is worded
    /// from the value, in `SessionLoss+Text.swift`.
    public var message: String {
        switch self {
        case .missingExecutable:
            "Zutto does not know where its own program is"

        case .pathTooLong(let bytes, let limit):
            "the socket's path is \(bytes) bytes long, and at most \(limit) fit"

        case .spawn(let reason):
            reason

        case .startFailed(let status, let message):
            "starting the session ended with status \(status): \(message)"

        case .timedOut:
            "starting the session did not end in time"

        case .unreachable(let code):
            "the session could not be connected to: \(String(cString: strerror(code)))"

        case .pipes(let code):
            "no pipe could be made: \(String(cString: strerror(code)))"

        case .hostNotReached(let reason):
            reason.isEmpty ? "the machine was not reached" : "the machine was not reached: \(reason)"

        case .remoteFailed(let command, let status):
            "zutto-session \(command) ended with status \(status) on the machine"

        case .sessionsRefused:
            "the machine's ssh server refused one more session on the shared connection (MaxSessions)"

        case .agentMissing(.mac):
            "the Mac has no link to Zutto Agent of this build kind"

        case .agentMissing(.linux):
            "zutto-session was not found on the machine, or cannot be run there"

        case .agentTooOld(.mac):
            "Zutto Agent on the Mac is older than this app needs"

        case .agentTooOld(.linux):
            "zutto-session on the machine is older than this app needs"

        case .needsThePerson(let reason):
            reason.isEmpty ? "the way to the machine waits for the person" : "the way to the machine waits for the person: \(reason)"
        }
    }
}
