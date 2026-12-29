//
//  SSHConnections.swift
//  Zutto
//

import os

/// The shared connections to the machines, each made, kept and ended by the system's
/// `ssh` through a socket of its own (`SSHConnection`, `SSHControlPath`).
final class SSHConnections: RemoteConnecting {
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")

    let ssh: any SSHRunning

    /// Makes the argument lists for a machine, which says where the socket of its
    /// shared connection is.
    let commands: (RemoteMachine) -> SSHCommandLine

    /// The connection to each machine, by where its socket is. A machine whose
    /// destination changed is another connection: its socket is elsewhere. One that
    /// was ended stays here: there is one gate for a socket, also while a try that
    /// was given up is still under way, so that its end cannot take away a
    /// connection that was asked for again meanwhile.
    private var connections: [String: SSHConnection] = [:]

    /// - Parameters:
    ///   - ssh: What runs `ssh`.
    ///   - commands: Makes the argument lists for a machine. A test keeps the
    ///     socket of the shared connection in a folder of its own with it.
    init(ssh: any SSHRunning, commands: @escaping (RemoteMachine) -> SSHCommandLine = SSHCommandLine.init(for:)) {
        self.ssh = ssh
        self.commands = commands
    }

    func whenOpen(to machine: RemoteMachine) async -> SessionLaunchError? {
        let commands = commands(machine)
        let path = commands.controlPath.path
        let connection = connections[path] ?? SSHConnection(commands: commands, ssh: ssh)

        connections[path] = connection

        return await connection.whenOpen()
    }

    func doubt(_ machine: RemoteMachine) {
        connections[commands(machine).controlPath.path]?.doubt()
    }

    func replace(_ machine: RemoteMachine) {
        logger.notice("The connection to \"\(machine.name, privacy: .public)\" is dead, and is made anew")
        connections[commands(machine).controlPath.path]?.replace()
    }

    func number(of machine: RemoteMachine) -> Int? {
        connections[commands(machine).controlPath.path]?.made
    }

    func disconnect(from machine: RemoteMachine) {
        let commands = commands(machine)

        logger.notice("The connection to \"\(machine.name, privacy: .public)\" is ended")

        // One that is known ends itself, also when it is still being made. One that
        // is not may be there from a launch before, or from the person's login.
        guard let connection = connections[commands.controlPath.path] else {
            ssh.spawn(commands.close)

            return
        }

        connection.end()
    }

    func disconnectAll() {
        guard !connections.isEmpty else {
            return
        }

        logger.notice("The app quits: its \(self.connections.count, privacy: .public) connection(s) to machines are ended")

        for connection in connections.values {
            connection.endNow()
        }
    }

    func loginCommand(for machine: RemoteMachine) -> String {
        let commands = commands(machine)

        // The folder has to be there for the connection the person makes by hand.
        _ = commands.controlPath.prepareFolder()

        return commands.login
    }
}
