//
//  RemotesHandler.swift
//  Hangar
//

import os

/// Carries out what knowing the remote machines asks for, and reports the answers as
/// actions. The log says what was read and what was not, as the window does.
final class RemotesHandler {
    /// Receives an answer, as the action that tells the window.
    var onAction: (RemotesAction) -> Void = { _ in }

    private let loader: any RemoteMachinesLoading
    private let sessions: any TerminalSessionManaging
    private let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Remotes")

    /// - Parameters:
    ///   - loader: What reads the list of machines.
    ///   - sessions: What runs the terminals behind the tabs, and with them the
    ///     connections to the machines.
    init(loader: any RemoteMachinesLoading, sessions: any TerminalSessionManaging) {
        self.loader = loader
        self.sessions = sessions
    }

    func execute(_ effect: RemotesEffect) {
        switch effect {
        case .load:
            load()

        case .disconnect(let machine):
            sessions.disconnect(from: machine)

        case .logIn(let machine, let tab):
            sessions.enter(sessions.loginCommand(for: machine), in: tab)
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

    /// What the log says of a machine that was read.
    private static func line(for machine: RemoteMachine) -> String {
        let line = "Remote machine \"\(machine.name)\": \(machine.destination.text)"

        return machine.isEnabled ? line : line + ", switched off"
    }
}
