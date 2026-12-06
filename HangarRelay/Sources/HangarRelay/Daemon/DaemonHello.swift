//
//  DaemonHello.swift
//  Hangar
//

import Darwin

/// What a daemon says of itself when it is asked `hello`.
public nonisolated struct DaemonHello: Equatable, Sendable {
    /// Which build of Hangar Agent it runs (`ProgramBuild.text`), or `nil` when it
    /// did not say: it is then taken for another build.
    public var build: String?

    /// Where the program is that it starts sessions from.
    public var executable: String?

    /// The daemon's process.
    public var pid: pid_t?

    public init(build: String? = nil, executable: String? = nil, pid: pid_t? = nil) {
        self.build = build
        self.executable = executable
        self.pid = pid
    }

    /// What a reply to `hello` says.
    public init(_ reply: DaemonReply) {
        self.init(build: reply.build, executable: reply.executable, pid: reply.pid)
    }
}
