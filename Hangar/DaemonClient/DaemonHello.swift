//
//  DaemonHello.swift
//  Hangar
//

import Darwin

/// What a daemon says of itself when it is asked `hello`.
nonisolated struct DaemonHello: Equatable, Sendable {
    /// Which build of Hangar's program it runs (`ProgramBuild.text`), or `nil` when
    /// it did not say: it is then taken for another build.
    var build: String?

    /// Where the program is that it starts sessions from.
    var executable: String?

    /// The daemon's process.
    var pid: pid_t?

    /// Whether the sessions it starts answer for themselves to the system's privacy.
    var disclaims: Bool?

    init(build: String? = nil, executable: String? = nil, pid: pid_t? = nil, disclaims: Bool? = nil) {
        self.build = build
        self.executable = executable
        self.pid = pid
        self.disclaims = disclaims
    }

    /// What a reply to `hello` says.
    init(_ reply: DaemonReply) {
        self.init(build: reply.build, executable: reply.executable, pid: reply.pid, disclaims: reply.disclaims)
    }
}
