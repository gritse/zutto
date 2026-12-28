//
//  SessionLoss.swift
//  Zutto
//

/// Why a tab's session is gone, when the window did not let go of it.
///
/// A tab on the relay has no shell without its session, and no session inside the app
/// to fall back to. So the tab says what happened, in its terminal, and stays open for
/// the person to read it and close it, and the tab's state says so too
/// (`SessionAttachmentPhase.lost`). How each is worded is each app's.
///
/// What ended the connection decides which it is (`SessionClientListener`):
///
/// | What ended the connection | The loss |
/// |---|---|
/// | No session listens, or the connection ended before the session's `hello` | `unreachable` |
/// | It ended after `hello` without `CLOSE`; `CLOSE` `terminated` | `sessionEnded` |
/// | `CLOSE` `protocol`; bytes that cannot be read; no `hello` in time | `protocolError` |
/// | `CLOSE` `replaced` | `replaced` |
/// | No version in common, and the session's newest is below this app's oldest | `olderVersion` |
/// | No version in common otherwise; `CLOSE` `version`; `CLOSE` with a reason this build does not know | `otherVersion` |
/// | No session could be started | `couldNotStart` |
///
/// A session on another machine is reached through a program, `ssh`, and whatever
/// ends that program ends the connection too. So there what ended the connection is
/// judged with how the program ended (`RemoteStatus`), and three more can come of it.
/// None of them says that the session is gone, and none ever has a new session
/// started in the tab's place:
///
/// | What ended the connection | The loss |
/// |---|---|
/// | The machine was not reached, or the program there is missing, too old or failed, for a session that was started before | `couldNotReach` |
/// | The connection ended after `hello` and the program did not end as one whose session ended | `connectionLost` |
/// | A session is there and takes no connection, or said no `hello` in time over `ssh` | `noAnswer` |
///
/// Only "the machine answered, and no session listens" is `unreachable` there, and
/// only a session that ended is `sessionEnded`.
public nonisolated enum SessionLoss: Equatable, Sendable {
    /// No session could be started for the tab, because of this.
    case couldNotStart(SessionLaunchError)

    /// A session that was started before could not be asked for, because of this:
    /// the machine it is on was not reached, or the program there could not be
    /// run. The session may well run on.
    case couldNotReach(SessionLaunchError)

    /// The connection to a session on another machine was lost while the two
    /// spoke: the network went, or what carried the connection was ended. The
    /// session runs on.
    case connectionLost

    /// A session is there and does not answer: it takes no connection, or took one
    /// and said nothing in time over a link that may be slow. It may be stopped or
    /// busy, and is not known to be broken.
    case noAnswer

    /// No session is there to speak to: nothing listens on its socket, or the
    /// connection ended before the session said anything. At launch this is what
    /// "the session is gone" is made of, and the tab then gets a new one.
    case unreachable

    /// The session was there and has ended: its process is gone, or was told to end.
    case sessionEnded

    /// The session is there and cannot be spoken to: one side sent what the other
    /// could not read, or the session accepted the connection and said nothing.
    case protocolError

    /// Another window took the session: a second copy of the app that shows the
    /// same tabs. The session runs on, for that one.
    case replaced

    /// The session speaks only versions of the session protocol that are older than those
    /// this app speaks: it is there, and this app cannot use it.
    case olderVersion

    /// The session is newer: it speaks no version of the session protocol that this app
    /// speaks, or ended the connection for a reason this app does not know. It is there,
    /// and this app cannot use it.
    case otherVersion

    /// Whether the session still runs, as far as this side knows, with no way for
    /// this tab to speak to it. Closing such a tab ends the session by its process,
    /// or has the machine it is on asked to, because nothing else can.
    public var leavesASessionNobodyCanSpeakTo: Bool {
        switch self {
        case .protocolError, .olderVersion, .otherVersion, .couldNotReach, .connectionLost, .noAnswer: true
        case .couldNotStart, .unreachable, .sessionEnded, .replaced: false
        }
    }

    /// Whether trying again can bring the tab its session, on a machine that is not
    /// this Mac: the machine, the program there or the connection was the trouble,
    /// and may not be any more. A session that ended, one another Zutto shows and
    /// one that speaks otherwise are as they are.
    public var canBeTriedAgain: Bool {
        switch self {
        case .couldNotStart, .couldNotReach, .connectionLost, .noAnswer: true
        case .unreachable, .sessionEnded, .protocolError, .replaced, .olderVersion, .otherVersion: false
        }
    }

    /// Whether a new session may take this one's place when a tab finds it so at
    /// launch: the session is known to be gone. Its machine answered and nothing
    /// listens, or it ended. Every other loss leaves a session that may run.
    public var saysTheSessionIsGone: Bool {
        switch self {
        case .unreachable, .sessionEnded: true
        case .couldNotStart, .couldNotReach, .connectionLost, .noAnswer, .protocolError, .replaced, .olderVersion, .otherVersion: false
        }
    }
}
