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
    /// - Parameters:
    ///   - arguments: The `ssh` that carries it: `connect` by the session's name, or
    ///     a Mac's agent's `attach` by its socket.
    ///   - end: The `ssh` that ends the session, for one started just now that is
    ///     left behind, or `nil`.
    ///   - isNew: Whether the session was started for the tab just now.
    func connect(_ client: SessionClient, running arguments: [String], ending end: [String]?, on machine: RemoteMachine, isNew: Bool, name: String) {
        let onAMac = machine.isMac

        let child: SessionChild

        do throws(SessionLaunchError) {
            child = try ssh.bridge(arguments)
        } catch {
            logger.error("No ssh could be started for the session \(name, privacy: .public): \(error.message, privacy: .public)")
            client.lose(isNew ? .couldNotStart(error) : .couldNotReach(error))

            if isNew, let end {
                ssh.spawn(end)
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
            let ending = await RemoteEnding.of(child, within: Self.endTimeout)
            let found = RemoteStatus.loss(ofConnect: ending.how, greeted: greeted, isNew: isNew, said: ending.said)
            let loss = onAMac ? RemoteStatus.onAMac(found) : found

            // A session that was started just now and never spoke is ended, should
            // it be there: its tab starts another when it is tried again.
            let isLeftBehind = isNew && !greeted && ending.how != .exited(SessionExitStatus.noSession)

            self?.connectionEnded(
                as: loss,
                after: ending.how,
                said: ending.said,
                on: machine,
                name: name,
                ending: isLeftBehind ? end : nil
            )

            return loss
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
        said: String,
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

        if RemoteStatus.putsConnectionInDoubt(ending, said: said) {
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
        case .couldNotReach(.sessionsRefused):
            false

        case .couldNotStart, .couldNotReach, .protocolError, .otherVersion:
            true

        case .connectionLost, .noAnswer, .unreachable, .sessionEnded, .replaced:
            false
        }
    }
}
