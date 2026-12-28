//
//  SessionClient+Attaching.swift
//  Zutto
//

import os
import ZuttoProtocol

// Attaching to a session on another machine, by the socket its agent told, through the
// agent's program there (`attach`) on the app's way to the machine
// (`MachineConnection`), and saying what was lost when that connection ends without a
// word from the session.

extension SessionClient {
    private static let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remote")

    /// How long the program that carried a connection has to end once the connection
    /// did, for its end to say what was lost.
    private static let endTimeout = Duration.seconds(2)

    /// A client of the session behind a socket on a machine. It is there at once,
    /// without a connection yet, and the rest goes on in a task: the machine's
    /// connection is waited for, and the agent's `attach` run on it carries the
    /// protocol. What goes wrong is a loss the client tells, and which loss is decided
    /// by how that program ended (`RemoteStatus`): only a machine that answered says
    /// that a session is gone. Nothing is run for a client that was closed while the
    /// connection was waited for.
    ///
    /// - Parameters:
    ///   - socket: The session's socket as the machine's agent told it, or `nil` when
    ///     its catalog has no such session, which is lost as `unreachable` at once.
    ///   - name: Which session it is, for the log.
    ///   - kind: What the machine is, which chooses the agent's program and how its
    ///     end reads.
    ///   - connection: The app's way to the machine.
    ///   - build: The build kind whose agent is reached.
    ///   - zutto: Which Zutto attaches: what the app names itself to every session
    ///     and to the catalogs' state (`CatalogState.zutto`), by which it tells its
    ///     own window from another's.
    ///   - takingBack: Whether the session is taken from another Zutto's window that
    ///     shows it, which only the person asks for. An attach an app makes by
    ///     itself says `false`: the session then refuses it as replaced, and the
    ///     other window stays.
    ///   - pictureBytes: How many bytes of pictures the app takes after a paint
    ///     (`WireHello.pictureBytes`), or `nil` for an app that says nothing of them
    ///     and is sent none.
    ///   - helloTimeout: How long the session has to say `hello` once the program
    ///     runs. A link can be slow.
    public static func attached(
        to socket: String?,
        named name: String,
        on kind: RemoteMachineKind,
        through connection: any MachineConnection,
        of build: SessionBuild,
        zutto: String,
        takingBack: Bool,
        pictureBytes: Int? = nil,
        helloTimeout: Duration
    ) -> SessionClient {
        var hello = WireHello.current.naming(zutto: zutto, keepingOthers: !takingBack)

        hello.pictureBytes = pictureBytes

        let client = SessionClient(hello: hello, isOnThisMac: false)

        client.reconnectsWhenLost = true

        guard let socket else {
            client.lose(.unreachable)

            return client
        }

        Task {
            if let error = await connection.whenOpen() {
                logger.error("The session \(name, privacy: .public) could not be attached to: \(error.message, privacy: .public)")
                client.lose(.couldNotReach(error))

                return
            }

            guard !client.isClosed else {
                return
            }

            await client.connect(running: .attach(socket, on: kind, of: build), named: name, on: kind, through: connection, helloTimeout: helloTimeout)
        }

        return client
    }

    /// Runs the program that carries the protocol to the session, and takes its
    /// transport as the connection. How that program ends decides what the tab has
    /// lost, should the connection end without a word.
    private func connect(
        running command: AgentCommand,
        named name: String,
        on kind: RemoteMachineKind,
        through connection: any MachineConnection,
        helloTimeout: Duration
    ) async {
        let program: any MachineProgram

        do throws(SessionLaunchError) {
            program = try await connection.run(command)
        } catch {
            Self.logger.error("No program could be run to carry the connection to the session \(name, privacy: .public): \(error.message, privacy: .public)")
            lose(.couldNotReach(error))

            return
        }

        // A session that says nothing in time may be behind a connection whose
        // network is gone: the next to need the machine has the connection proven.
        let helloTimedOut: @MainActor @Sendable () -> Void = {
            connection.doubt()
        }

        // The end is asked about on the main actor, where the machine's connection is
        // used. Neither closure holds the client: one that is dropped ends its
        // connection.
        connect(program.transport, helloTimeout: helloTimeout, timeoutLoss: .noAnswer, helloTimedOut: helloTimedOut) { greeted in
            let ending = await program.ending(within: SessionClient.endTimeout)
            let loss = RemoteStatus.loss(ofConnect: ending.how, greeted: greeted, said: ending.said, on: kind)

            SessionClient.connectionEnded(as: loss, after: ending.how, said: ending.said, through: connection, name: name)

            return loss
        }
    }

    /// What follows from a connection that ended without a word: the log says how,
    /// and a connection to the machine that itself failed under it is put in doubt.
    private static func connectionEnded(as loss: SessionLoss, after ending: RemoteEnding, said: String, through connection: any MachineConnection, name: String) {
        let words = "The connection to the session \(name) ended (\(ending)): \(loss)"

        if isSomethingWrong(loss) {
            logger.error("\(words, privacy: .public)")
        } else {
            logger.notice("\(words, privacy: .public)")
        }

        if RemoteStatus.putsConnectionInDoubt(ending, said: said) {
            connection.doubt()
        }
    }

    /// Whether a loss is logged as an error: something is wrong that somebody has
    /// to mend, or a tab that was asked for did not come up, as on this Mac. A
    /// machine that went away from a tab that had its session, a connection that
    /// was lost or ended, and a session that is gone or does not answer are what
    /// working on another machine brings: they are told in the tab, and merely
    /// noted in the log.
    static func isSomethingWrong(_ loss: SessionLoss) -> Bool {
        switch loss {
        case .couldNotReach(.hostNotReached):
            false

        // A new tab without a session, whatever the reason. And a program there
        // that is missing, too old, or failed in a way of its own.
        case .couldNotReach(.sessionsRefused):
            false

        case .couldNotStart, .couldNotReach, .protocolError, .olderVersion, .otherVersion:
            true

        case .connectionLost, .noAnswer, .unreachable, .sessionEnded, .replaced:
            false
        }
    }
}
