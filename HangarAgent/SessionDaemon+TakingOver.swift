//
//  SessionDaemon+TakingOver.swift
//  Hangar Agent
//

import HangarRelay

// Opening the catalog, and taking it over from an older agent that holds its lock
// (`CatalogHandover`): the lock and the socket are taken once that agent let them
// go, tried again for a moment.

extension SessionDaemon {
    /// How many times the lock is tried after a hand-over, a tenth of a second apart.
    nonisolated static let takeOverTries = 30

    /// Opens the catalog; when another agent holds its lock, has it handed over if
    /// this agent is newer, and opens it then.
    static func openTakingOver(
        _ place: CatalogPlace,
        socket: String,
        hello: CatalogReply,
        holding: any SessionHolding,
        agent: Int,
        log: SessionLog
    ) async -> DaemonCatalog.Opening {
        let opening = DaemonCatalog.open(place, socket: socket, hello: hello, holding: holding, log: log)

        guard case .held = opening, await CatalogHandover.takeOver(socket: socket, agent: agent, log: log) else {
            return opening
        }

        for _ in 0..<takeOverTries {
            let again = DaemonCatalog.open(place, socket: socket, hello: hello, holding: holding, log: log)

            guard case .held = again else {
                return again
            }

            try? await Task.sleep(for: .milliseconds(100))
        }

        log.error("The catalog was handed over, and its lock is still held: it is left to whoever holds it")

        return .held
    }
}
