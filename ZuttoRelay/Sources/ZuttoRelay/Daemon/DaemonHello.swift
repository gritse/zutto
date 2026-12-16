//
//  DaemonHello.swift
//  Zutto
//

import Foundation

/// What a daemon says of itself when it is asked `hello`.
public nonisolated struct DaemonHello: Equatable, Sendable {
    /// Which build of Zutto Agent it runs (`ProgramBuild.text`), or `nil` when it
    /// did not say: it is then taken for another build.
    public var build: String?

    /// Where the program is that it starts sessions from.
    public var executable: String?

    /// The daemon's process.
    public var pid: pid_t?

    /// The agent's build number (`CFBundleVersion`), which the agent's socket says.
    public var agent: Int?

    /// When the agent's copy was installed, which the agent's socket says
    /// (`AgentOrder`).
    public var installed: Int?

    public init(build: String? = nil, executable: String? = nil, pid: pid_t? = nil, agent: Int? = nil, installed: Int? = nil) {
        self.build = build
        self.executable = executable
        self.pid = pid
        self.agent = agent
        self.installed = installed
    }

    /// Where the agent stands against another, when it said its number.
    public var order: AgentOrder? {
        AgentOrder(number: agent, installed: installed)
    }

    /// What a reply to `hello` says.
    public init(_ reply: DaemonReply) {
        self.init(build: reply.build, executable: reply.executable, pid: reply.pid)
    }
}
