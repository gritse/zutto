//
//  RemoteSessionLauncher+Connecting.swift
//  Hangar
//

import Foundation
import os
import HangarRelay

// Connecting to a session on another machine, and saying what a tab has lost when
// that connection ends without a word from the session.

extension RemoteSessionLauncher {
    /// Starts the `ssh` that carries the protocol to a session, and hands the client
    /// its connection. How that `ssh` ends decides what the tab has lost, should the
    /// connection end without a word.
    ///
    /// - Parameter isNew: Whether the session was started for the tab just now.
    func connect(_ client: SessionClient, to session: SessionID, on machine: RemoteMachine, isNew: Bool, name: String) {
        let commands = commands(machine)
        let child: SessionChild

        do throws(SessionLaunchError) {
            child = try ssh.bridge(commands.connect(session))
        } catch {
            logger.error("No ssh could be started for the session \(name, privacy: .public): \(error.message, privacy: .public)")
            client.lose(isNew ? .couldNotStart(error) : .couldNotReach(error))

            if isNew {
                ssh.spawn(commands.end(session))
            }

            return
        }

        let transport = DescriptorTransport(reading: child.reading, writing: child.writing, log: .app(logger, process: child.pid))

        // A session that says nothing in time may be behind a connection whose
        // network is gone: the next to need the machine has the connection made anew.
        let helloTimedOut = { [connections] in
            connections.doubt(machine)
        }

        client.connect(transport, helloTimeout: helloTimeout, timeoutLoss: .noAnswer, helloTimedOut: helloTimedOut) { [weak self] greeted in
            let ending = await Self.ending(of: child)
            let loss = RemoteStatus.loss(ofConnect: ending.how, greeted: greeted, isNew: isNew, said: ending.said)

            // A session that was started just now and never spoke is ended, should
            // it be there: its tab starts another when it is tried again.
            let isLeftBehind = isNew && !greeted && ending.how != .exited(SessionExitStatus.noSession)

            await self?.connectionEnded(
                as: loss,
                after: ending.how,
                on: machine,
                name: name,
                ending: isLeftBehind ? commands.end(session) : nil
            )

            return loss
        }
    }

    /// How the `ssh` that carried a connection ended, and what it complained of,
    /// once the connection is over. Its end follows the connection's within a
    /// moment. Should it not, nothing is known of it.
    private nonisolated static func ending(of child: SessionChild) async -> (how: RemoteEnding, said: String) {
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
    /// how, a shared connection that `ssh` itself failed over is put in doubt, and a
    /// session that was left behind is ended.
    ///
    /// - Parameter end: The `ssh` that ends the session that was left behind, if one was.
    private func connectionEnded(
        as loss: SessionLoss,
        after ending: RemoteEnding,
        on machine: RemoteMachine,
        name: String,
        ending end: [String]?
    ) {
        let words = "The connection to the session \(name) ended (\(ending)): \(loss)"

        if Self.isSomethingWrong(loss) {
            logger.error("\(words, privacy: .public)")
        } else {
            logger.notice("\(words, privacy: .public)")
        }

        if RemoteStatus.isOfSSHItself(ending) {
            connections.doubt(machine)
        }

        if let end {
            ssh.spawn(end)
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
        case .couldNotStart, .couldNotReach, .protocolError, .otherVersion:
            true

        case .connectionLost, .noAnswer, .unreachable, .sessionEnded, .replaced:
            false
        }
    }
}
