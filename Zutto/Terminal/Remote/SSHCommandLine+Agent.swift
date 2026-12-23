//
//  SSHCommandLine+Agent.swift
//  Zutto
//

import ZuttoRelay

// The argument lists that reach a machine's agent, of the build kind that asks, with
// the words that run it there (`AgentCommand`), and the machine's connections kept
// alive.

nonisolated extension SSHCommandLine {
    /// How many seconds a machine's connection may be silent before `ssh` asks
    /// whether the machine is there, and how many questions may go unanswered.
    static let aliveInterval = 15
    static let aliveCountMax = 3

    /// What keeps a machine's connection alive: its agent's connection lasts as long
    /// as the window, and a network that went is found out within a minute.
    var alive: [String] {
        ["-o", "ServerAliveInterval=\(Self.aliveInterval)", "-o", "ServerAliveCountMax=\(Self.aliveCountMax)"]
    }

    /// The machine's agent run with a command's words, over the machine's shared
    /// connection: `ssh` hands the words to the machine's shell as one line.
    func agent(_ command: AgentCommand) -> [String] {
        common + alive + ["-o", "ControlMaster=no", "--", destination.text] + command.words
    }

    /// Carries the catalog's protocol to the machine's agent (`AgentCommand.connect`).
    func connectAgent(of build: SessionBuild) -> [String] {
        agent(.connect(on: kind, of: build))
    }

    /// Carries the session protocol to a holder on the machine, by its socket as the
    /// machine's catalog has it, through the agent's program (`AgentCommand.attach`).
    func attach(_ socket: String, of build: SessionBuild) -> [String] {
        agent(.attach(socket, on: kind, of: build))
    }
}
