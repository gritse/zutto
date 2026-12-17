//
//  RemoteSessionLauncher+Attaching.swift
//  Zutto
//

import Foundation
import os
import ZuttoRelay

// Attaching a tab of a machine in the list to its session's holder there, by the
// socket its agent told, through the agent's program (`attach`), as Zutto there would.

extension RemoteSessionLauncher {
    func attach(_ socket: String?, for tab: WorkspaceTab.ID, on machine: RemoteMachine, saying hello: WireHello) -> any ShellRelaying {
        let client = SessionClient(hello: hello, isOnThisMac: false)

        client.reconnectsWhenLost = true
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

            connect(client, running: commands(machine).attach(socket, of: build), on: machine, name: name)
        }

        return client
    }
}
