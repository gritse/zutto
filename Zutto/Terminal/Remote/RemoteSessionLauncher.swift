//
//  RemoteSessionLauncher.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// Attaches a tab of another machine's catalog to its session's holder there with the
/// system's `ssh`, and speaks the session protocol to it through the agent's program
/// (`attach`), by the socket the machine's agent told.
///
/// Every `ssh` for a machine rides one connection, which is there before anything
/// else is run (`RemoteConnecting`): the launcher hands the client both as the Mac's
/// way to the machine (`SSHMachineConnection`).
///
/// As on this Mac, `attach` returns at once with a client that has no connection yet,
/// and the rest goes on in a task. What goes wrong is a loss the client tells, and
/// which loss is decided by how `ssh` ended (`RemoteStatus`): only a machine that
/// answered says that a session is gone. How a session is attached to, and what
/// follows from the end of its connection, is the client's
/// (`SessionClient+Attaching.swift`).
final class RemoteSessionLauncher: RemoteSessionLaunching {
    private let ssh: any SSHRunning

    /// The shared connection to each machine.
    private let connections: any RemoteConnecting

    /// The build kind whose agent is reached on the machine.
    private let build: SessionBuild

    /// How long a session has to say `hello` once `ssh` runs. A link can be slow.
    private let helloTimeout: Duration

    /// Makes the argument lists for a machine.
    private let commands: (RemoteMachine) -> SSHCommandLine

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

    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine, takingBack: Bool) -> any ShellRelaying {
        SessionClient.attached(
            to: socket,
            named: "\(socket ?? "a session not in the catalog") of \(tab) on \"\(machine.name)\"",
            on: machine.kind,
            through: SSHMachineConnection(machine: machine, ssh: ssh, connections: connections, commands: commands(machine)),
            of: build,
            zutto: ThisZutto.id,
            takingBack: takingBack,
            pictureBytes: WireHello.mostPictureBytes,
            helloTimeout: helloTimeout
        )
    }
}
