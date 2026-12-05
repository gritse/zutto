//
//  RemoteSessionLauncher.swift
//  Hangar
//

import Foundation
import os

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
/// Every `ssh` for a machine rides one connection, which is made first, once
/// (`SSHConnection`). The session program is run by its name, and is the person's to
/// put on the machine: nothing is installed.
///
/// As on this Mac, `launch` returns at once with a client that has no connection yet,
/// and the rest goes on in a task. What goes wrong is a loss the client tells, and
/// which loss is decided by how `ssh` ended (`RemoteStatus`): only a machine that
/// answered and has no such session says that a session is gone.
///
/// Nothing here connects to a session but for a tab, or to end it: a session takes
/// whoever connects for its window.
final class RemoteSessionLauncher: RemoteSessionLaunching {
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Remote")

    private let ssh: any SSHRunning

    /// The build new sessions belong to, which their names start with.
    private let build: SessionBuild

    /// How long a session has to say `hello` once `ssh` runs. A link can be slow.
    private let helloTimeout: Duration

    /// Makes the argument lists for a machine, which says where the socket of its
    /// shared connection is.
    private let commands: (RemoteMachine) -> SSHCommandLine

    /// The shared connection to each machine, by where its socket is.
    private var connections: [String: SSHConnection] = [:]

    /// How long `hangar-session start` has to end, through `ssh`.
    static let startTimeout = Duration.seconds(20)

    /// How long the `ssh` that carried a connection has to end once the connection
    /// did, for its end to say what was lost.
    static let endTimeout = Duration.seconds(2)

    /// - Parameters:
    ///   - ssh: What runs `ssh`. Without one, the system's.
    ///   - build: The build new sessions belong to. Without one, this app's.
    ///   - helloTimeout: How long a session has to say `hello`. A test shortens it.
    ///   - commands: Makes the argument lists for a machine. A test keeps the
    ///     socket of the shared connection in a folder of its own with it.
    init(
        ssh: any SSHRunning = SystemSSH(),
        build: SessionBuild = SessionBuild(bundleIdentifier: Bundle.main.bundleIdentifier),
        helloTimeout: Duration = .seconds(30),
        commands: @escaping (RemoteMachine) -> SSHCommandLine = SSHCommandLine.init(for:)
    ) {
        self.ssh = ssh
        self.build = build
        self.helloTimeout = helloTimeout
        self.commands = commands
    }

    func launch(for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> LaunchedSession {
        let id = SessionID(build: build, uuid: UUID())

        // The session chooses its shell, which one of an older program cannot.
        let client = SessionClient(requiring: [WireFeature.hostShell], isOnThisMac: false)
        let connection = connection(to: machine)
        let name = "\(id.remoteName) of \(tab) on \"\(machine.name)\""

        // The task holds the client until the session is started or could not be.
        Task {
            switch await start(id, for: client, over: connection) {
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
                ssh.spawn(connection.commands.end(id))

            case .listens:
                logger.notice("The session \(name, privacy: .public) was started")
                connect(client, to: id, over: connection, isNew: true, name: name)
            }
        }

        return LaunchedSession(id: id, session: client)
    }

    func rejoin(_ session: SessionID, for tab: WorkspaceTab.ID, on machine: RemoteMachine) -> any ShellRelaying {
        // No shell is started, so nothing is needed of the session beyond the version.
        let client = SessionClient(isOnThisMac: false)
        let connection = connection(to: machine)
        let name = "\(session.remoteName) of \(tab) on \"\(machine.name)\""

        Task {
            if let error = await connection.whenOpen() {
                logger.error("The session \(name, privacy: .public) could not be looked for: \(error.message, privacy: .public)")

                // The machine did not answer, which says nothing of its sessions.
                client.lose(.couldNotReach(error))

                return
            }

            guard !client.isClosed else {
                return
            }

            connect(client, to: session, over: connection, isNew: false, name: name)
        }

        return client
    }

    func end(_ session: SessionID, on machine: RemoteMachine) {
        logger.notice("The session \(session.remoteName, privacy: .public) on \"\(machine.name, privacy: .public)\" is told to end")

        // It rides the shared connection when that is there, and makes one of its
        // own otherwise. Nobody waits for it: this is called while the app quits too.
        ssh.spawn(commands(machine).end(session))
    }

    func disconnect(from machine: RemoteMachine) {
        let commands = commands(machine)

        logger.notice("The connection to \"\(machine.name, privacy: .public)\" is ended")

        connections[commands.controlPath.path] = nil
        ssh.spawn(commands.close)
    }

    func loginCommand(for machine: RemoteMachine) -> String {
        let commands = commands(machine)

        // The folder has to be there for the connection the person makes by hand.
        _ = commands.controlPath.prepareFolder()

        // The next tab finds what the person's login left, by asking for it again.
        connections[commands.controlPath.path]?.reset()

        return commands.login
    }

    /// The shared connection to a machine. A machine whose destination changed is
    /// another connection: its socket is elsewhere.
    private func connection(to machine: RemoteMachine) -> SSHConnection {
        let commands = commands(machine)
        let path = commands.controlPath.path

        if let connection = connections[path] {
            return connection
        }

        let connection = SSHConnection(commands: commands, ssh: ssh)

        connections[path] = connection

        return connection
    }

    /// What came of starting a session on a machine.
    private enum Started {
        /// A session of that name listens there.
        case listens

        /// The tab closed while the machine was being reached: nothing was started.
        case notAskedFor

        case failed(SessionLaunchError)
    }

    /// Has `hangar-session start` start the session on the machine.
    private func start(_ id: SessionID, for client: SessionClient, over connection: SSHConnection) async -> Started {
        if let error = await connection.whenOpen() {
            return .failed(error)
        }

        guard !client.isClosed else {
            return .notAskedFor
        }

        let ending: RemoteStatus.Ending
        var said = ""

        do throws(ProcessRunError) {
            let run = try await ssh.run(connection.commands.start(id), timeout: Self.startTimeout)

            ending = .exited(run.status)
            said = String(decoding: run.errors, as: UTF8.self)
        } catch {
            ending = .cutShort
            said = error.message
        }

        guard let failure = RemoteStatus.failure(ofStart: ending, said: said) else {
            return .listens
        }

        if RemoteStatus.isOfSSHItself(ending) {
            // Nothing came back, so a session may listen there all the same.
            connection.reset()
            ssh.spawn(connection.commands.end(id))
        }

        return .failed(failure)
    }

    /// Starts the `ssh` that carries the protocol to a session, and hands the client
    /// its connection. How that `ssh` ends decides what the tab has lost, should the
    /// connection end without a word.
    private func connect(
        _ client: SessionClient,
        to session: SessionID,
        over connection: SSHConnection,
        isNew: Bool,
        name: String
    ) {
        let child: SessionChild

        do throws(SessionLaunchError) {
            child = try ssh.bridge(connection.commands.connect(session))
        } catch {
            logger.error("No ssh could be started for the session \(name, privacy: .public): \(error.message, privacy: .public)")
            client.lose(isNew ? .couldNotStart(error) : .couldNotReach(error))

            if isNew {
                ssh.spawn(connection.commands.end(session))
            }

            return
        }

        let transport = DescriptorTransport(reading: child.reading, writing: child.writing, log: .app(logger, process: child.pid))

        client.connect(transport, helloTimeout: helloTimeout, timeoutLoss: .noAnswer) { [weak self] greeted in
            let ending = await Self.ending(of: child)
            let loss = RemoteStatus.loss(ofConnect: ending.how, greeted: greeted, isNew: isNew, said: ending.said)

            await self?.connectionEnded(to: session, over: connection, as: loss, after: ending.how, greeted: greeted, isNew: isNew, name: name)

            return loss
        }
    }

    /// How the `ssh` that carried a connection ended, and what it complained of,
    /// once the connection is over. Its end follows the connection's within a
    /// moment. Should it not, nothing is known of it.
    private nonisolated static func ending(of child: SessionChild) async -> (how: RemoteStatus.Ending, said: String) {
        let ended = await TimeLimit.result(within: endTimeout) {
            (await child.ended.value, await child.complaints.value)
        }

        switch ended {
        case .some((.exited(let status), let said)):
            return (.exited(status), said)

        case .some((.signalled, let said)):
            return (.cutShort, said)

        case nil:
            return (.unknown, "")
        }
    }

    /// What follows here from a connection that ended without a word: the log says
    /// how, a connection `ssh` failed on is not counted on, and a session that was
    /// started just now and never spoke is ended, should it be there.
    private func connectionEnded(
        to session: SessionID,
        over connection: SSHConnection,
        as loss: SessionLoss,
        after ending: RemoteStatus.Ending,
        greeted: Bool,
        isNew: Bool,
        name: String
    ) {
        logger.error(
            "The connection to the session \(name, privacy: .public) ended (\(String(describing: ending), privacy: .public)): \(String(describing: loss), privacy: .public)"
        )

        if RemoteStatus.isOfSSHItself(ending) {
            connection.reset()
        }

        if isNew, !greeted, ending != .exited(SessionExitStatus.noSession) {
            ssh.spawn(connection.commands.end(session))
        }
    }
}
