//
//  SessionDaemon+TakingOver.swift
//  Zutto Agent
//

import ZuttoRelay

// Opening the catalog, and taking it over from an older agent that holds its lock
// (`CatalogHandover`). The daemon leaves the catalog, and exits with 0, only when the
// one that holds it said it is as new or newer. Once `retire` was sent, the lock is
// tried again for a moment, also when no answer came, as the older one may have let it
// go; whoever holds it then is asked again, a few times, and when nothing comes of it
// the daemon ends with a status that is not 0, so that the system starts it again (on
// Linux, the next `connect`).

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

        for round in 0..<times.rounds {
            if let taken = await retake(open, tries: 2, pause: times.lockAgain) {
                // Held by nobody when first tried: a start, not a hand-over.
                return round == 0 ? taken : takenOver(taken)
            }

            switch await CatalogHandover.ask(socket: socket, order: order, times: times, log: log) {
            case .kept:
                return .held

            case .handedOver, .retireUnanswered:
                if let taken = await retake(open, tries: times.retakes, pause: times.retakePause) {
                    return takenOver(taken)
                }

            case .askAgain, .noAnswer:
                // Whoever held the lock may have let it go meanwhile: tried at once.
                if let taken = await retake(open, tries: 1, pause: .zero) {
                    return takenOver(taken)
                }

                try? await Task.sleep(for: times.roundPause)
            }
        }

        log.error("The catalog was not handed over to this agent, which is newer than the one that keeps it or could not tell: it is started again later")

        return .notTakenOver
    }

    /// A catalog opened after another agent was asked for it: one it kept, whose
    /// lost sessions are its own to have started again, not this one's.
    private static func takenOver(_ opening: DaemonCatalog.Opening) -> DaemonCatalog.Opening {
        if case .served(let catalog) = opening {
            catalog.wasTakenOver = true
        }

        return opening
    }

    /// Tries the lock a number of times, a pause apart: what came of opening the
    /// catalog, or `nil` when it is still held.
    private static func retake(_ open: () -> DaemonCatalog.Opening, tries: Int, pause: Duration) async -> DaemonCatalog.Opening? {
        for attempt in 0..<tries {
            if attempt > 0 {
                try? await Task.sleep(for: pause)
            }

            let opening = open()

            guard case .held = opening else {
                return opening
            }
        }

        return nil
    }
}
