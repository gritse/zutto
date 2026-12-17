//
//  RemoteSessionLauncher.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

/// Attaches a tab of another machine's catalog to its session's holder there with the
/// system's `ssh`, and speaks the session protocol to it through the agent's program
/// (`attach`), by the socket the machine's agent told.
///
/// Every `ssh` for a machine rides one connection, which is there before anything
/// else is run (`RemoteConnecting`).
///
/// As on this Mac, `attach` returns at once with a client that has no connection yet,
/// and the rest goes on in a task. What goes wrong is a loss the client tells, and
/// which loss is decided by how `ssh` ended (`RemoteStatus`): only a machine that
/// answered says that a session is gone.
///
/// How a session is attached to is in `RemoteSessionLauncher+Attaching.swift`, and
/// how it is connected to in `RemoteSessionLauncher+Connecting.swift`, which is why
/// what those files use here is not private.
final class RemoteSessionLauncher: RemoteSessionLaunching {
    let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")

    let ssh: any SSHRunning

    /// The shared connection to each machine.
    let connections: any RemoteConnecting

    /// The build kind whose agent is reached on the machine.
    let build: SessionBuild

    /// How long a session has to say `hello` once `ssh` runs. A link can be slow.
    let helloTimeout: Duration

    /// Makes the argument lists for a machine.
    let commands: (RemoteMachine) -> SSHCommandLine

    /// How long the `ssh` that carried a connection has to end once the connection
    /// did, for its end to say what was lost.
    static let endTimeout = Duration.seconds(2)

    /// - Parameters:
    ///   - ssh: What runs `ssh`.
    ///   - connections: What keeps the shared connection to each machine, over the
    ///     same `ssh`.
    ///   - build: The build kind whose agent is reached. Without one, this app's.
    ///   - helloTimeout: How long a session has to say `hello`. A test shortens it.
    ///   - commands: Makes the argument lists for a machine. A test keeps the
    ///     socket of the shared connection in a folder of its own with it.
    init(
        ssh: any SSHRunning,
        connections: any RemoteConnecting,
        build: SessionBuild = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier),
        helloTimeout: Duration = .seconds(30),
        commands: @escaping (RemoteMachine) -> SSHCommandLine = SSHCommandLine.init(for:)
    ) {
        self.ssh = ssh
        self.connections = connections
        self.build = build
        self.helloTimeout = helloTimeout
        self.commands = commands
    }
}
