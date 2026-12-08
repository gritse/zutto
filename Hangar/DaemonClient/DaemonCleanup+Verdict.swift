//
//  DaemonCleanup+Verdict.swift
//  Hangar
//

import HangarRelay

// What becomes of an old copy, decided from what its daemon says it holds and whether
// the system has its launch agent. Whether a process runs from it is asked last,
// before anything is removed.

nonisolated extension DaemonCleanup {
    /// What an old copy's daemon says of its sessions.
    enum Holding: Equatable, Sendable {
        /// It holds this many.
        case sessions(Int)

        /// It answered, and cannot say: it does not know the question, or its
        /// answer cannot be read. It counts as holding some.
        case unknown

        /// No daemon was reached.
        case noDaemon
    }

    /// What is done with an old copy.
    enum Verdict: Equatable, Sendable {
        case keep

        /// Boot its launch agent out, and remove the copy once no process runs
        /// from it.
        case bootOutAndRemove

        /// Boot its launch agent out and remove the copy, if nothing runs from it
        /// and no daemon answers, now and after a while: a daemon that keeps
        /// ending, or one the system holds back.
        case bootOutAndRemoveUnlessItRuns

        /// Remove the copy once no process runs from it.
        case remove
    }

    /// Where a copy stands against the catalog (0.6).
    nonisolated enum Standing: Equatable, Sendable {
        /// Its daemon keeps the catalog, as the agent's socket says: never cleaned,
        /// whatever it holds of its own program, as it may have adopted another
        /// copy's holders.
        case keeper

        /// Another copy keeps the catalog and comes after it in `AgentOrder`: its
        /// daemon handed the catalog over, or left it, and exited with 0, so the
        /// system does not start it again, and it never takes the catalog back.
        case retired

        /// Neither, or it cannot be told: no catalog is kept, or the keeper comes
        /// before it, or a number cannot be read.
        case other
    }

    /// | Its daemon says | Its launch agent | Against the catalog | Verdict |
    /// |---|---|---|---|
    /// | | | keeps it | keep |
    /// | some sessions | | | keep |
    /// | no sessions | | | boot it out, and remove the copy |
    /// | it cannot say | | | keep |
    /// | nothing: no daemon | loaded | retired | boot it out at once, and remove the copy once nothing runs from it |
    /// | nothing: no daemon | loaded | other | boot it out, and remove the copy, if nothing runs from it now and after a while |
    /// | nothing: no daemon | not loaded | | remove the copy |
    ///
    /// A retired copy's sessions run on from its files, which stay until the last
    /// one ends.
    static func verdict(_ holding: Holding, isLoaded: Bool, standing: Standing) -> Verdict {
        guard standing != .keeper else {
            return .keep
        }

        return switch holding {
        case .sessions(let count):
            count > 0 ? .keep : .bootOutAndRemove

        case .unknown:
            .keep

        case .noDaemon where isLoaded:
            standing == .retired ? .bootOutAndRemove : .bootOutAndRemoveUnlessItRuns

        case .noDaemon:
            .remove
        }
    }

    /// What asking a daemon `sessions` came to.
    static func holding(_ answer: Result<Int, DaemonAskError>) -> Holding {
        switch answer {
        case .success(let count):
            .sessions(count)

        case .failure(.notReached):
            .noDaemon

        case .failure:
            .unknown
        }
    }
}
