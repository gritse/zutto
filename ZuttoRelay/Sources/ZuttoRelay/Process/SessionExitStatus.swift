//
//  SessionExitStatus.swift
//  Zutto
//

import Foundation

/// What `zutto-session` exits with, and what each status means for the command that
/// was asked for.
///
/// These numbers are an interface between versions: the app on one machine runs the
/// program on another through `ssh`, where it may be older or newer than the app, and
/// goes by the status alone. So a status keeps its meaning, and a new meaning gets a
/// number of its own. What the program prints is for a person to read, but for one
/// thing: the first line `start` and `end` print is the session's process id, and
/// whatever follows it is ignored.
///
/// | Status | `start` | `connect` | `end` |
/// |---|---|---|---|
/// | 0 | The session listens | The connection ended | The session was told to end |
/// | 64 `EX_USAGE` | Not a command of this version, or no session is named | the same | the same |
/// | 69 `EX_UNAVAILABLE` | The session could not listen | No session listens there | No session listens there |
/// | 70 `EX_SOFTWARE` | The session ended before it said anything | | |
/// | 71 `EX_OSERR` | A pipe or the session's process could not be made | Something is there that cannot be connected to | The session could not be told |
/// | 73 `EX_CANTCREAT` | A session listens there already | | |
/// | 75 `EX_TEMPFAIL` | The session did not listen in time | A session is there and does not answer | A session is there and does not answer |
/// | 77 `EX_NOPERM` | | What listens there is another user's | What listens there is another user's |
///
/// `serve` ends with 0 when the session was done, with 69 and 73 as `start` does, and
/// with 143 when SIGTERM ended it.
///
/// Of these only 69 from `connect` says by itself that a session is gone: the machine
/// was reached, the program ran, and nothing listens. 0 from `connect` says that the
/// connection ended, which is the end of a session only when the session had spoken
/// on it: `connect` ends with 0 too when its own input ends. Whoever starts a new
/// session in a tab's place goes by those two alone, 69 and a session that spoke and
/// then ended. 64 from a command this version does not know is how an older program
/// says that it is older.
public nonisolated enum SessionExitStatus {
    /// What was asked for was done.
    public static let done = EXIT_SUCCESS

    /// The program was started the wrong way: with a command this version does not
    /// know, with a session that is asked for by neither an absolute path nor a
    /// name, or with one whose socket's path is too long.
    public static let usage = EX_USAGE

    /// `start`: the session could not listen. `connect` and `end`: no session
    /// listens there.
    public static let noSession = EX_UNAVAILABLE

    /// `start`: the session ended before it said anything.
    package static let endedEarly = EX_SOFTWARE

    /// The system refused something: a pipe, a process, a connection to something
    /// that is there, a signal.
    public static let systemFailure = EX_OSERR

    /// `start`: a session listens on that socket already, and is left as it is.
    /// Whoever asked can connect to it.
    public static let listensAlready = EX_CANTCREAT

    /// Try again: the session did not listen in time, or one is there and does not
    /// answer.
    public static let noAnswer = EX_TEMPFAIL

    /// What listens there is another user's, and is neither connected to nor ended.
    package static let notOurs = EX_NOPERM
}
