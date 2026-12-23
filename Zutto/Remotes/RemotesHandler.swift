//
//  RemotesHandler.swift
//  Zutto
//

import os

/// Carries out what knowing the remote machines asks for, and reports the answers as
/// actions. The log says what was read and what was not, as the window does.
final class RemotesHandler {
    /// Receives an answer, as the action that tells the window.
    var onAction: (RemotesAction) -> Void = { _ in }

    private let loader: any RemoteMachinesLoading
    private let connections: any RemoteConnecting
    private let enter: (String, WorkspaceTab.ID) -> Void
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "Remotes")

    /// - Parameters:
    ///   - loader: What reads the list of machines.
    ///   - connections: What keeps the shared connection to each machine.
    ///   - enter: Enters a command in the shell of a tab, as if it had been typed
    ///     there: how the line that logs in to a machine reaches a terminal.
    init(
        loader: any RemoteMachinesLoading,
        connections: any RemoteConnecting,
        enter: @escaping (String, WorkspaceTab.ID) -> Void
    ) {
        self.loader = loader
        self.connections = connections
        self.enter = enter
    }

    func execute(_ effect: RemotesEffect) {
        switch effect {
        case .load:
            load()

        case .write(let edit):
            write(edit)

        case .disconnect(let machine):
            connections.disconnect(from: machine)

        case .disconnectAll:
            connections.disconnectAll()

        case .logIn(let machine, let tab):
            enter(connections.loginCommand(for: machine), tab)
        }
    }

    private func load() {
        do {
            let list = try loader.load()

            for machine in list.machines {
                logger.notice("\(Self.line(for: machine), privacy: .public)")
            }

            for problem in list.problems {
                logger.warning("Ignored in remotes.json: \(problem.message, privacy: .public)")
            }

            onAction(.loaded(list))
        } catch {
            logger.error("\(error.message, privacy: .public)")
            onAction(.loadFailed(message: error.message))
        }
    }

    private func write(_ edit: RemotesEdit) {
        do {
            try loader.edit(edit)
        } catch {
            logger.error("\(error.message, privacy: .public)")
            onAction(.writeFailed(message: error.messageOfAChange))

            return
        }

        onAction(.written)
    }

    /// What the log says of a machine that was read.
    private static func line(for machine: RemoteMachine) -> String {
        let line = "Remote machine \"\(machine.name)\": \(machine.destination.text)"

        return machine.isEnabled ? line : line + ", switched off"
    }
}
