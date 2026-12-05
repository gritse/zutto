//
//  RemoteSessionLauncher+Starting.swift
//  Hangar
//

import Foundation

// Starting a session on another machine: what a launch does after it returned, up to
// the point where a session of the name listens there.

extension RemoteSessionLauncher {
    /// What came of starting a session on a machine.
    enum Started {
        /// A session of that name listens there.
        case listens

        /// The tab closed while the machine was being reached: nothing was started.
        case notAskedFor

        case failed(SessionLaunchError)
    }

    /// Has `hangar-session start` start the session on the machine, once the shared
    /// connection to it is there.
    func start(_ id: SessionID, for client: SessionClient, on machine: RemoteMachine) async -> Started {
        if let error = await connections.whenOpen(to: machine) {
            return .failed(error)
        }

        guard !client.isClosed else {
            return .notAskedFor
        }

        let commands = commands(machine)
        let ending: RemoteEnding
        var said = ""

        do throws(ProcessRunError) {
            let run = try await ssh.run(commands.start(id), timeout: Self.startTimeout)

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
            // Nothing came back: the connection it rode may be dead, and a session
            // may listen there all the same.
            connections.doubt(machine)
            ssh.spawn(commands.end(id))
        }

        return .failed(failure)
    }
}
