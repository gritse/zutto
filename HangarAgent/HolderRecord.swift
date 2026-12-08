//
//  HolderRecord.swift
//  Hangar Agent
//

import HangarRelay

/// What the agent knows of the holder of one socket (`Holders`): one being
/// started, one that runs and is watched for its end, or one told to end; and the
/// last one seen to end, which the system may still list for a moment.
@MainActor
struct HolderRecord {
    enum Phase {
        /// Being started; `endWhenStarted` when its session was closed meanwhile.
        case starting(Task<SessionStarter.Outcome, Never>, endWhenStarted: Bool)

        case running(HolderEndWatch)

        /// Told to end (SIGTERM), and killed if it is still there after a while.
        case ending(HolderEndWatch)
    }

    var phase: Phase?

    var ended: HolderProcess?

    /// The watch of the holder that runs or is ending.
    var watch: HolderEndWatch? {
        switch phase {
        case .running(let watch), .ending(let watch):
            watch

        case .starting, nil:
            nil
        }
    }

    /// Whether its holder is being started or told to end.
    var isStartingOrEnding: Bool {
        switch phase {
        case .starting, .ending:
            true

        case .running, nil:
            false
        }
    }
}
