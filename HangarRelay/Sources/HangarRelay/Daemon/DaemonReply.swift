//
//  DaemonReply.swift
//  Hangar
//

import Darwin

/// What the daemon answers, as it is written: one line of JSON.
///
/// ```
/// {"build":"16777234.5123.90112.1796516400.0","daemon":1,"disclaims":true,"executable":"/Applications/Hangar.app/Contents/MacOS/Hangar","pid":412}
/// {"pid":4321,"status":0}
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

    /// In the answer to `hello`: which build of Hangar's program the daemon runs
    /// (`ProgramBuild`).
    public var build: String?

    /// In the answer to `hello`: the daemon's process. In the answer to `start`:
    /// the session's.
    public var pid: Int32?

    /// In the answer to `hello`: where the program is that the daemon starts
    /// sessions from.
    public var executable: String?

    /// In the answer to `hello`: whether the sessions it starts answer for
    /// themselves to the system's privacy.
    public var disclaims: Bool?

    /// How what was asked went: 0, or the status that says what went wrong.
    public var status: Int32?

    /// What went wrong, in words, for the log.
    public var message: String?

    /// The version of what this daemon speaks.
    public static let version = 1

    /// The answer to `hello`.
    public static func hello(build: ProgramBuild?, pid: pid_t, executable: String, disclaims: Bool) -> DaemonReply {
        DaemonReply(daemon: version, build: build?.text, pid: pid, executable: executable, disclaims: disclaims)
    }

    /// The answer to a `start`, as starting the session went.
    public static func started(_ outcome: SessionStarter.Outcome) -> DaemonReply {
        DaemonReply(pid: outcome.pid, status: outcome.status, message: outcome.message.isEmpty ? nil : outcome.message)
    }

    /// The answer to what was done and needs no more said.
    public static let done = DaemonReply(status: SessionExitStatus.done)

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
        case disclaims
        case status
        case message
    }
}
