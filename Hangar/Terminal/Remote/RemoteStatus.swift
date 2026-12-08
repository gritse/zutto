//
//  RemoteStatus.swift
//  Hangar
//

import Foundation
import HangarRelay

/// What it means for a tab how a command ended that was run on another machine through
/// `ssh`. Nothing but the way it ended decides: the statuses of the session program
/// are an interface (`SessionExitStatus`), the machine's shell has two of its own, and
/// `ssh` one.
///
/// | Ended with | `start` | `connect`, before the session's `hello` |
/// |---|---|---|
/// | 0 | the session listens | the connection ended before the session spoke: lost, not gone |
/// | 64 | the program is too old | the program is too old |
/// | 69 | it could not listen | no session listens: gone, the only status that says so |
/// | 70, 71 | it could not be started | 71: something is there that cannot be connected to |
/// | 73 | a session of that name listens already: connect | |
/// | 75 | it did not listen in time | a session is there and does not answer |
/// | 77 | | what listens is another user's |
/// | 126, 127 | the machine's shell cannot run the program, or did not find it | the same |
/// | 255, a signal, no end in time | the machine was not reached | the same |
///
/// After the session's `hello`, a `connect` that ended with 0 had a session that
/// ended, and anything else is a connection that was lost.
///
/// So a session is gone in two cases, and both need the machine to have answered: no
/// session listens there (69), or the session spoke and then ended. A `connect` that
/// ends with 0 before the session spoke says neither: it ends so when its own input
/// ends, and a machine that runs another command in its place, as a `ForceCommand`
/// does, ends so too. A session that is really gone answers 69 the next time.
///
/// What `ssh` wrote to standard error is read for three things: its last line is
/// quoted as why the machine was not reached; "No route to host" adds the hint about
/// Local Network, which macOS may refuse Hangar's own `ssh`; and "Session open refused
/// by peer" is the machine's `sshd` refusing one more session on the shared connection
/// (`MaxSessions`), which puts nothing in doubt.
nonisolated enum RemoteStatus {
    /// What the machine's shell ends with when it finds a file it may not run.
    static let notRunnable: Int32 = 126

    /// What the machine's shell ends with when it does not find the program.
    static let notFound: Int32 = 127

    /// What `ssh` itself ends with when it fails: it did not reach the machine, was
    /// refused there, or had to ask the person something it may not ask.
    static let sshFailed: Int32 = 255

    /// How many characters of what `ssh` said last are quoted.
    static let longestReason = 200

    // MARK: start

    /// Why `start` did not leave a session that listens, or `nil` when one listens:
    /// the one it started, or one of that name that was there.
    static func failure(ofStart ending: RemoteEnding, said: String) -> SessionLaunchError? {
        switch ending {
        case .exited(SessionExitStatus.done), .exited(SessionExitStatus.listensAlready):
            nil

        case .exited(let status):
            failure(ofAProgramThatDidNotRun: status, said: said) ?? .startFailed(status: status, message: reason(in: said))

        case .cutShort, .unknown:
            .hostNotReached(reason: reason(in: said))
        }
    }

    /// Whether it was `ssh` that ended this way, and not the command on the
    /// machine: nothing came back from there, so nothing is known of what the
    /// command did. A `start` may have left a session all the same, which whoever
    /// started it has ended, to be safe. And the shared connection the command rode
    /// is in doubt: the next to need it has it made anew and not merely asked about
    /// (`RemoteConnecting.doubt`). Nothing is ended for it.
    /// Whether the shared connection the command rode is in doubt after it ended
    /// this way: `ssh` itself ended it, and not because the machine's `sshd` refused
    /// one more session, which a connection that works does.
    static func putsConnectionInDoubt(_ ending: RemoteEnding, said: String) -> Bool {
        isOfSSHItself(ending) && !isSessionRefused(said)
    }

    static func isOfSSHItself(_ ending: RemoteEnding) -> Bool {
        switch ending {
        case .exited(sshFailed), .cutShort, .unknown: true
        case .exited: false
        }
    }

    // MARK: connect

    /// What a tab has lost when the `ssh` that carried its connection ended, and the
    /// connection with it, without a word from the session.
    ///
    /// - Parameters:
    ///   - greeted: Whether the session had said `hello`.
    ///   - isNew: Whether the session was started for the tab just now. One that
    ///     never spoke could not be started, as far as the tab goes. One the tab
    ///     had before could not be reached.
    static func loss(ofConnect ending: RemoteEnding, greeted: Bool, isNew: Bool, said: String) -> SessionLoss {
        guard !greeted else {
            return ending == .exited(SessionExitStatus.done) ? .sessionEnded : .connectionLost
        }

        guard !isNew else {
            return .couldNotStart(failure(ofConnect: ending, said: said))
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
            return .couldNotReach(failure(ofConnect: ending, said: said))
        }
    }

    /// Why a `connect` that ended this way before the session spoke brought no
    /// session.
    private static func failure(ofConnect ending: RemoteEnding, said: String) -> SessionLaunchError {
        switch ending {
        case .exited(let status):
            failure(ofAProgramThatDidNotRun: status, said: said) ?? .remoteFailed(command: "connect", status: status)

        case .cutShort, .unknown:
            .hostNotReached(reason: reason(in: said))
        }
    }

    // MARK: Both

    /// The failure a status names that is not the session program's own: the
    /// machine was not reached, its shell did not find the program or cannot run
    /// it, or the program does not know the command. `nil` for any other status.
    private static func failure(ofAProgramThatDidNotRun status: Int32, said: String) -> SessionLaunchError? {
        switch status {
        case sshFailed where isSessionRefused(said): .sessionsRefused
        case sshFailed: .hostNotReached(reason: reason(in: said))
        case notFound: .toolMissing
        case notRunnable: .toolNotRunnable
        case SessionExitStatus.usage: .toolTooOld
        default: nil
        }
    }

    /// What `ssh` said last, for the person: the last line that has something on
    /// it, without what would break a line or move the cursor, and cut where it
    /// gets long. Empty when nothing was said.
    static func reason(in said: String) -> String {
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
