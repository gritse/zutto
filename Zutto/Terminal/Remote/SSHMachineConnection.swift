//
//  SSHMachineConnection.swift
//  Zutto
//

import os
import ZuttoRelay

/// A machine in the list as the Mac reaches it: with the system's `ssh`, over the
/// shared connection everything for the machine rides (`RemoteConnecting`), which is
/// what is waited for, put in doubt and replaced. A program is an `ssh` of its own that rides
/// it (`SSHCommandLine.agent`).
final class SSHMachineConnection: MachineConnection {
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")

    private let machine: RemoteMachine
    private let ssh: any SSHRunning
    private let connections: any RemoteConnecting
    private let commands: SSHCommandLine

    /// - Parameters:
    ///   - ssh: What runs `ssh`.
    ///   - connections: What keeps the shared connection to each machine.
    ///   - commands: The argument lists for the machine.
    init(machine: RemoteMachine, ssh: any SSHRunning, connections: any RemoteConnecting, commands: SSHCommandLine) {
        self.machine = machine
        self.ssh = ssh
        self.connections = connections
        self.commands = commands
    }

    func whenOpen() async -> SessionLaunchError? {
        await connections.whenOpen(to: machine)
    }

    func run(_ command: AgentCommand) async throws(SessionLaunchError) -> any MachineProgram {
        SSHProgram(try ssh.bridge(commands.agent(command)), logger: logger)
    }

    func doubt() {
        connections.doubt(machine)
    }

    func replace() {
        connections.replace(machine)
    }

    var number: Int? {
        connections.number(of: machine)
    }
}
