//
//  RemoteSessionLauncher.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

/// Starts the session of a tab on another machine with the system's `ssh`, and speaks
/// the session protocol to it through `hangar-session connect` there.
///
/// ```
/// launch ── ssh ──► hangar-session start <name> ──► hangar-session serve (stays)
///    │                     exits 0                          │ listens
///    └── ssh ──► hangar-session connect <name> ──► socket ◄─┘
///         ▲ the protocol, on ssh's standard input and output
/// ```
///
/// Every `ssh` for a machine rides one connection, which is there before anything
/// else is run (`RemoteConnecting`). The session program is run by its name, and is
/// the person's to put on the machine: nothing is installed.
///
/// As on this Mac, `launch` returns at once with a client that has no connection yet,
/// and the rest goes on in a task. What goes wrong is a loss the client tells, and
/// which loss is decided by how `ssh` ended (`RemoteStatus`): only a machine that
/// answered says that a session is gone.
///
/// Nothing here connects to a session but for a tab, or to end it: a session takes
/// whoever connects for its window.
///
/// How a session is started is in `RemoteSessionLauncher+Starting.swift`, and how it
/// is connected to in `RemoteSessionLauncher+Connecting.swift`, which is why what
/// those files use here is not private.
final class RemoteSessionLauncher: RemoteSessionLaunching {
    let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Remote")

    let ssh: any SSHRunning

    /// The shared connection to each machine.
    let connections: any RemoteConnecting

    /// The build new sessions belong to, which their names start with.
    let build: SessionBuild

    /// How long a session has to say `hello` once `ssh` runs. A link can be slow.
    let helloTimeout: Duration

    /// Makes the argument lists for a machine.
    let commands: (RemoteMachine) -> SSHCommandLine

    /// How long `hangar-session start` has to end, through `ssh`.
    static let startTimeout = Duration.seconds(20)

    /// How long the `ssh` that carried a connection has to end once the connection
    /// did, for its end to say what was lost.
    static let endTimeout = Duration.seconds(2)

    /// - Parameters:
    ///   - ssh: What runs `ssh`.
    ///   - connections: What keeps the shared connection to each machine, over the
    ///     same `ssh`.
    ///   - build: The build new sessions belong to. Without one, this app's.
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

    func launch(for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> LaunchedSession {
        let id = SessionID(build: build, uuid: UUID())

        // The session chooses its shell, which one of an older program cannot.
        let client = SessionClient(requiring: [WireFeature.hostShell], isOnThisMac: false)
        let name = "\(id.remoteName) of \(tab) on \"\(machine.name)\""

        // The task holds the client until the session is started or could not be.
        Task {
            switch await start(id, for: client, on: machine) {
            case .failed(let error):
                logger.error("The session \(name, privacy: .public) could not be started: \(error.message, privacy: .public)")

                // The tab says so, and stays open.
                client.lose(.couldNotStart(error))

            case .notAskedFor:
                logger.notice("The session \(name, privacy: .public) was not started: its tab closed meanwhile")

            // The tab closed meanwhile: the session would wait for a window that
            // never comes.
            case .listens where client.isClosed:
                logger.notice("The session \(name, privacy: .public) was started for a tab that closed meanwhile, and is ended")
                ssh.spawn(commands(machine).end(id))

            case .listens:
                logger.notice("The session \(name, privacy: .public) was started")
                connect(client, running: commands(machine).connect(id), ending: commands(machine).end(id), on: machine, isNew: true, name: name)
            }
        }

        return LaunchedSession(id: id, session: client)
    }

    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> any ShellRelaying {
        // No shell is started, so nothing is needed of the session beyond the version.
        let client = SessionClient(isOnThisMac: false)
        let name = "\(session.remoteName) of \(tab) on \"\(machine.name)\""

        Task {
            if let error = await connections.whenOpen(to: machine) {
                logger.error("The session \(name, privacy: .public) could not be looked for: \(error.message, privacy: .public)")

                // The machine did not answer, which says nothing of its sessions.
                client.lose(.couldNotReach(error))

                return
            }

            guard !client.isClosed else {
                return
            }

            connect(client, running: commands(machine).connect(session), ending: commands(machine).end(session), on: machine, isNew: false, name: name)
        }

        return client
    }

    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> any ShellRelaying {
        let client = SessionClient(isOnThisMac: false)
        let name = "\(socket ?? "a session not in the catalog") of \(tab) on \"\(machine.name)\""

        guard let socket else {
            client.lose(.unreachable)

            return client
        }

        Task {
            if let error = await connections.whenOpen(to: machine) {
                logger.error("The session \(name, privacy: .public) could not be attached to: \(error.message, privacy: .public)")
                client.lose(.couldNotReach(error))

                return
            }

            guard !client.isClosed else {
                return
            }

            connect(client, running: commands(machine).attach(socket, of: build), ending: nil, on: machine, isNew: false, name: name)
        }

        return client
    }

    func end(_ session: SessionID, on machine: RemoteMachine) {
        logger.notice("The session \(session.remoteName, privacy: .public) on \"\(machine.name, privacy: .public)\" is told to end")

        // It rides the shared connection when that is there, and makes one of its
        // own otherwise. Nobody waits for it: this is called while the app quits too.
        ssh.spawn(commands(machine).end(session))
    }
}
