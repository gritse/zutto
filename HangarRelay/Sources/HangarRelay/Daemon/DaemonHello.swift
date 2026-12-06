//
//  DaemonHello.swift
//  Hangar
//

import Darwin

/// What a daemon says of itself when it is asked `hello`.
public nonisolated struct DaemonHello: Equatable, Sendable {
    /// Which build of Hangar's program it runs (`ProgramBuild.text`), or `nil` when
    /// it did not say: it is then taken for another build.
    public var build: String?

    /// Where the program is that it starts sessions from.
    public var executable: String?

    /// The daemon's process.
    public var pid: pid_t?

    /// Whether the sessions it starts answer for themselves to the system's privacy.
    public var disclaims: Bool?

    public init(build: String? = nil, executable: String? = nil, pid: pid_t? = nil, disclaims: Bool? = nil) {
        self.build = build
        self.executable = executable
        self.pid = pid
        self.disclaims = disclaims
    }

    /// What a reply to `hello` says.
    public init(_ reply: DaemonReply) {
        self.init(build: reply.build, executable: reply.executable, pid: reply.pid, disclaims: reply.disclaims)
    }
}
