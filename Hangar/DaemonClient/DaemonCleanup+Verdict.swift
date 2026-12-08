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

    /// | Its daemon says | Its launch agent | Another copy keeps the catalog | Verdict |
    /// |---|---|---|---|
    /// | some sessions | | | keep |
    /// | no sessions | | | boot it out, and remove the copy |
    /// | it cannot say | | | keep |
    /// | nothing: no daemon | loaded | yes | boot it out at once, and remove the copy once nothing runs from it |
    /// | nothing: no daemon | loaded | no | boot it out, and remove the copy, if nothing runs from it now and after a while |
    /// | nothing: no daemon | not loaded | | remove the copy |
    ///
    /// A copy with no daemon while another keeps the catalog was retired: its
    /// daemon handed the catalog over, or left it to a newer one, and exited with 0,
    /// so the system does not start it again, and it never takes the catalog back.
    /// Its sessions run on from its files, which stay until the last one ends.
    static func verdict(_ holding: Holding, isLoaded: Bool, isRetired: Bool) -> Verdict {
        switch holding {
        case .sessions(let count):
            count > 0 ? .keep : .bootOutAndRemove

        case .unknown:
            .keep

        case .noDaemon where isLoaded:
            isRetired ? .bootOutAndRemove : .bootOutAndRemoveUnlessItRuns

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
