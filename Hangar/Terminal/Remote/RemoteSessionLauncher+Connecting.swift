//
//  RemoteSessionLauncher+Connecting.swift
//  Hangar
//

import Foundation
import os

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

        client.connect(transport, helloTimeout: helloTimeout, timeoutLoss: .noAnswer) { [weak self] greeted in
            let ending = await Self.ending(of: child)
            let loss = RemoteStatus.loss(ofConnect: ending.how, greeted: greeted, isNew: isNew, said: ending.said)

            // A session that was started just now and never spoke is ended, should
            // it be there: its tab starts another when it is tried again.
            let isLeftBehind = isNew && !greeted && ending.how != .exited(SessionExitStatus.noSession)

            await self?.connectionEnded(as: loss, after: ending.how, name: name, ending: isLeftBehind ? commands.end(session) : nil)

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

    /// Says in the log how a connection ended without a word, and has a session
    /// ended that was left behind. A machine that says its session is gone is no
    /// failure: the tab gets a new one, or says so.
    ///
    /// - Parameter end: The `ssh` that ends the session that was left behind, if one was.
    private func connectionEnded(as loss: SessionLoss, after ending: RemoteEnding, name: String, ending end: [String]?) {
        let words = "The connection to the session \(name) ended (\(ending)): \(loss)"

        if loss.saysTheSessionIsGone {
            logger.notice("\(words, privacy: .public)")
        } else {
            logger.error("\(words, privacy: .public)")
        }

        if let end {
            ssh.spawn(end)
        }
    }
}
