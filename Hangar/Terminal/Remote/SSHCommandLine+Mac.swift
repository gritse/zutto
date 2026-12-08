//
//  SSHCommandLine+Mac.swift
//  Hangar
//

import HangarRelay

// The argument lists for a Mac in the list (`"kind": "mac"`): its agent's link of the
// build kind that asks, and its connections kept alive.

nonisolated extension SSHCommandLine {
    /// How many seconds a Mac's connection may be silent before `ssh` asks whether
    /// the machine is there, and how many questions may go unanswered.
    static let aliveInterval = 15
    static let aliveCountMax = 3

    /// What keeps a Mac's connection alive, and nothing for Linux.
    var alive: [String] {
        guard keepsAlive else {
            return []
        }

        return ["-o", "ServerAliveInterval=\(Self.aliveInterval)", "-o", "ServerAliveCountMax=\(Self.aliveCountMax)"]
    }

    /// The agent's link on a Mac, for the machine's shell: in Application Support of
    /// the build kind that asks, so that a debug build reaches the debug agent.
    static func agentLink(of build: SessionBuild) -> String {
        "\"$HOME/Library/Application Support/\(build.supportFolder)/bin/\(DaemonProgram.linkName)\""
    }

    /// Carries the catalog's protocol to a Mac's agent, through its link.
    func connectAgent(of build: SessionBuild) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, Self.agentLink(of: build), DaemonProgram.connectWord]
    }

    /// Carries the session protocol to a holder on a Mac, by its socket as the
    /// machine's catalog has it, through the agent's link.
    func attach(_ socket: String, of build: SessionBuild) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text, Self.agentLink(of: build), DaemonProgram.attachWord, socket.shellQuoted]
    }
}
