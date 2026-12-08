//
//  DaemonReply.swift
//  Hangar
//

import Darwin

/// What the daemon answers, as it is written: one line of JSON.
///
/// ```
/// {"build":"bc945e6c102b83b836e3e92d5a008b9c773810b5","daemon":2,"executable":"/Users/…/Hangar Agent","pid":412}
/// {"pid":4321,"status":0}
/// {"sessions":3,"status":0}
/// {"message":"the session did not listen in time","status":75}
/// {"status":64}
/// ```
///
/// Every field can be missing: a daemon of another version says what it knows, and
/// what this app does not know is skipped. `status` is a number of
/// `SessionExitStatus`, as `hangar-session start` exits with it.
public nonisolated struct DaemonReply: Codable, Equatable, Sendable {
    /// In the answer to `hello`: the version of what the daemon speaks.
    public var daemon: Int?

    /// In the answer to `hello`: which build of Hangar Agent the daemon runs
    /// (`ProgramBuild`).
    public var build: String?

    /// In the answer to `hello`: the daemon's process. In the answer to `start`:
    /// the session's.
    public var pid: Int32?

    /// In the answer to `hello`: where the program is that the daemon starts
    /// sessions from.
    public var executable: String?

    /// In the answer to `sessions`: how many it holds (`DaemonRequest.sessions`).
    public var sessions: Int?

    /// How what was asked went: 0, or the status that says what went wrong.
    public var status: Int32?

    /// What went wrong, in words, for the log.
    public var message: String?

    /// The version of what this daemon speaks: 2 knows `sessions`.
    public static let version = 2

    /// The answer to `hello`.
    public static func hello(build: ProgramBuild?, pid: pid_t, executable: String) -> DaemonReply {
        DaemonReply(daemon: version, build: build?.text, pid: pid, executable: executable)
    }

    /// The answer to a `start`, as starting the session went.
    public static func started(_ outcome: SessionStarter.Outcome) -> DaemonReply {
        DaemonReply(pid: outcome.pid, status: outcome.status, message: outcome.message.isEmpty ? nil : outcome.message)
    }

    /// The status the per-build socket's `start` is answered with by an agent from
    /// 0.6's last step on, whether it keeps the catalog, cannot, or is handing it
    /// over: its sessions are the catalog's, started when a Hangar asks for one on the
    /// agent's socket, and no app of that version asks `start`. The word keeps its
    /// meaning, a session that could not be started (`SessionExitStatus.noSession`),
    /// which an older daemon whose catalog could not be served answered too.
    public static let startRefusedStatus = SessionExitStatus.noSession

    /// What that refusal says, for the log of whoever asked.
    public static let startRefusedMessage = "this agent starts sessions for its catalog only: ask its socket"

    /// The answer to `sessions`.
    public static func holding(_ sessions: Int) -> DaemonReply {
        DaemonReply(sessions: sessions, status: SessionExitStatus.done)
    }

    /// The answer to what cannot be read, or asks for something the daemon does
    /// not know.
    public static func refused(_ message: String? = nil) -> DaemonReply {
        DaemonReply(status: SessionExitStatus.usage, message: message)
    }

    private enum CodingKeys: String, CodingKey {
        case daemon
        case build
        case pid
        case executable
        case sessions
        case status
        case message
    }
}
