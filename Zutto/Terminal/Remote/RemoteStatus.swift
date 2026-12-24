//
//  RemoteStatus.swift
//  Zutto
//

import Foundation
import ZuttoProtocol

/// What it means for a tab how the command ended that carried its connection to its
/// session on another machine through `ssh`: the agent's `attach` by the holder's
/// socket. Nothing but the way it ended decides: the statuses of the session program
/// are an interface (`SessionExitStatus`), the machine's shell has two of its own, and
/// `ssh` one.
///
/// | Ended with, before the session's `hello` | |
/// |---|---|
/// | 0 | the connection ended before the session spoke: lost, not gone |
/// | 64 | the agent's program is too old |
/// | 69 | no session listens: gone, the only status that says so |
/// | 71 | something is there that cannot be connected to |
/// | 75 | a session is there and does not answer |
/// | 77 | what listens is another user's |
/// | 126, 127 | the machine's shell cannot run the agent's program, or did not find it |
/// | 2, with a shell's syntax error | the program is another processor's, which the shell read as a script |
/// | 255, a signal, no end in time | the machine was not reached |
///
/// After the session's `hello`, a connection that ended with 0 had a session that
/// ended, and anything else is a connection that was lost.
///
/// So a session is gone in two cases, and both need the machine to have answered: no
/// session listens there (69), or the session spoke and then ended. A connection that
/// ends with 0 before the session spoke says neither: it ends so when its own input
/// ends, and a machine that runs another command in its place, as a `ForceCommand`
/// does, ends so too. A session that is really gone answers 69 the next time.
///
/// What `ssh` wrote to standard error is read for three things: its last line is
/// quoted as why the machine was not reached; "No route to host" adds the hint about
/// Local Network, which macOS may refuse Zutto's own `ssh`; and "Session open refused
/// by peer" is the machine's `sshd` refusing one more session on the shared connection
/// (`MaxSessions`), which puts nothing in doubt.
public nonisolated enum RemoteStatus {
    /// What the machine's shell ends with when it finds a file it may not run.
    static let notRunnable: Int32 = 126

    /// What the machine's shell ends with when it does not find the program.
    static let notFound: Int32 = 127

    /// What the machine's shell ends with when it read a file as a script and could
    /// not: what a program built for another kind of processor comes to when the
    /// system cannot run it (`ENOEXEC`), and `sh`, or `env` through it, reads it as
    /// one, as `dash` and BusyBox's `ash` do.
    static let notAScript: Int32 = 2

    /// What a shell says of a file it cannot run or read as a script, as `dash`,
    /// BusyBox, `bash` and the system put it, in lower case.
    private static let cannotRunWords = ["syntax error", "exec format error", "cannot execute binary file"]

    /// Whether the machine's shell found no agent's program, or one it cannot run:
    /// 127 or 126, or 2 with a shell's syntax error or the system's "Exec format
    /// error" for a program of another processor's. The agent's program itself never
    /// ends with 2.
    static func cannotRunTheProgram(_ status: Int32, said: String) -> Bool {
        switch status {
        case notFound, notRunnable:
            true

        case notAScript:
            cannotRunWords.contains { said.lowercased().contains($0) }

        default:
            false
        }
    }

    /// What `ssh` itself ends with when it fails: it did not reach the machine, was
    /// refused there, or had to ask the person something it may not ask.
    public static let sshFailed: Int32 = 255

    /// How many characters of what `ssh` said last are quoted.
    static let longestReason = 200

    /// Whether the shared connection the command rode is in doubt after it ended
    /// this way: `ssh` itself ended it, and not because the machine's `sshd` refused
    /// one more session, which a connection that works does. The next to need it has
    /// it made anew and not merely asked about (`RemoteConnecting.doubt`).
    public static func putsConnectionInDoubt(_ ending: RemoteEnding, said: String) -> Bool {
        isOfSSHItself(ending) && !isSessionRefused(said)
    }

    /// Whether it was `ssh` that ended this way, and not the command on the
    /// machine: nothing came back from there, so nothing is known of what the
    /// command did.
    static func isOfSSHItself(_ ending: RemoteEnding) -> Bool {
        switch ending {
        case .exited(sshFailed), .cutShort, .unknown: true
        case .exited: false
        }
    }

    /// What a tab has lost when the `ssh` that carried its connection ended, and the
    /// connection with it, without a word from the session.
    ///
    /// - Parameters:
    ///   - greeted: Whether the session had said `hello`.
    ///   - kind: The machine's kind, whose agent's program was run.
    public static func loss(ofConnect ending: RemoteEnding, greeted: Bool, said: String, on kind: RemoteMachineKind) -> SessionLoss {
        guard !greeted else {
            return ending == .exited(SessionExitStatus.done) ? .sessionEnded : .connectionLost
        }

        switch ending {
        case .exited(SessionExitStatus.noSession):
            return .unreachable

        case .exited(SessionExitStatus.noAnswer):
            return .noAnswer

        // Nothing said that no session listens: the connection went, and the
        // session is not known to be gone.
        case .exited(SessionExitStatus.done), .unknown:
            return .connectionLost

        case .exited, .cutShort:
            return .couldNotReach(failure(ofConnect: ending, said: said, on: kind))
        }
    }

    /// Why a connection that ended this way before the session spoke brought no
    /// session.
    private static func failure(ofConnect ending: RemoteEnding, said: String, on kind: RemoteMachineKind) -> SessionLaunchError {
        switch ending {
        case .exited(let status):
            failure(ofAProgramThatDidNotRun: status, said: said, on: kind) ?? .remoteFailed(command: "connect", status: status)

        case .cutShort, .unknown:
            .hostNotReached(reason: reason(in: said))
        }
    }

    /// The failure a status names that is not the session program's own: the
    /// machine was not reached, its shell did not find the agent's program or cannot
    /// run it, or the program does not know the command. `nil` for any other status.
    private static func failure(ofAProgramThatDidNotRun status: Int32, said: String, on kind: RemoteMachineKind) -> SessionLaunchError? {
        switch status {
        case sshFailed where isSessionRefused(said): .sessionsRefused
        case sshFailed: .hostNotReached(reason: reason(in: said))
        case _ where cannotRunTheProgram(status, said: said): .agentMissing(kind)
        case SessionExitStatus.usage: .agentTooOld(kind)
        default: nil
        }
    }

    /// What `ssh` said last, for the person: the last line that has something on
    /// it, without what would break a line or move the cursor, and cut where it
    /// gets long. Empty when nothing was said.
    public static func reason(in said: String) -> String {
        let lines = said.split(whereSeparator: \.isNewline).map { line in
            String(String.UnicodeScalarView(line.unicodeScalars.filter { $0.properties.generalCategory != .control }))
                .trimmingCharacters(in: .whitespaces)
        }

        guard let last = lines.last(where: { !$0.isEmpty }) else {
            return ""
        }

        return last.count > longestReason ? String(last.prefix(longestReason)) + "…" : last
    }
}
