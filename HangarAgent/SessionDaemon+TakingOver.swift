//
//  SessionDaemon+TakingOver.swift
//  Hangar Agent
//

import HangarRelay

// Opening the catalog, and taking it over from an older agent that holds its lock
// (`CatalogHandover`). The daemon leaves the catalog, and exits with 0, only when the
// one that holds it said it is as new or newer. Once `retire` was sent, the lock is
// tried again for a moment, also when no answer came, as the older one may have let it
// go; whoever holds it then is asked again, a few times, and when nothing comes of it
// the daemon ends with a status that is not 0, so that the system starts it again.

extension SessionDaemon {
    /// Opens the catalog; when another agent holds its lock, has it handed over if
    /// this agent comes after it in `AgentOrder`, and opens it then.
    ///
    /// - Parameter order: This agent's place in the order, or `nil` when its build
    ///   number cannot be read.
    static func openTakingOver(
        _ place: CatalogPlace,
        socket: String,
        hello: CatalogReply,
        holding: any SessionHolding,
        order: AgentOrder?,
        times: CatalogHandover.Times = .usual,
        log: SessionLog
    ) async -> DaemonCatalog.Opening {
        let open = {
            DaemonCatalog.open(place, socket: socket, hello: hello, holding: holding, log: log)
        }

        for _ in 0..<times.rounds {
            let opening = open()

            guard case .held = opening else {
                return opening
            }

            switch await CatalogHandover.ask(socket: socket, order: order, times: times, log: log) {
            case .kept:
                return .held

            case .handedOver, .retireUnanswered:
                if let taken = await retake(open, times: times) {
                    return taken
                }

            case .askAgain, .noAnswer:
                try? await Task.sleep(for: times.roundPause)
            }
        }

        log.error("The catalog was not handed over to this agent, which is newer than the one that keeps it or could not tell: the system starts this one again")

        return .notTakenOver
    }

    /// Tries the lock for a moment after a hand-over: what came of opening the
    /// catalog, or `nil` when it is still held.
    private static func retake(_ open: () -> DaemonCatalog.Opening, times: CatalogHandover.Times) async -> DaemonCatalog.Opening? {
        for _ in 0..<times.retakes {
            let opening = open()

            guard case .held = opening else {
                return opening
            }

            try? await Task.sleep(for: times.retakePause)
        }

        return nil
    }
}
