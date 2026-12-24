//
//  CatalogRetry.swift
//  Zutto
//

/// When the window tries a machine's agent again by itself, after its connection ended or
/// it was not reached, as a value: how each `CatalogTrouble` is tried, and the waits.
///
/// | Why | Tried again |
/// |---|---|
/// | It hands the catalog over (`retiring`, 75, 76) | after a moment, at most `handOversAtMost` times without a good connection between |
/// | The machine, the connection or the agent was not reached, or stopped answering | after a wait that grows from half a second to two minutes, and at once when this Mac wakes |
/// | Zutto is not installed there, the agent is older or newer, or refused | never by itself: the person chooses Reconnect |
/// | The way to the machine waits for the person (`needsThePerson`) | never by itself: the person tries again once they saw to it |
///
/// This Mac's agent is never tried again here: its handler tries it by itself, a
/// limited number of times, and then the person chooses Retry. The tries in a row
/// count again from the first once a connection stayed a while (`stayedConnected`),
/// when the person asks, and when this Mac wakes.
nonisolated enum CatalogRetry: Equatable, Sendable {
    /// After a hand-over: a newer agent has the catalog a moment later.
    case afterHandOver

    /// After a wait that grows with each try in a row.
    case growing

    /// Not by itself.
    case never

    static let handOverWait = Duration.seconds(1)
    static let firstWait = Duration.milliseconds(500)
    static let longestWait = Duration.seconds(120)

    /// How many hand-overs in a row are followed by themselves: an agent that keeps
    /// handing over is said, and the person asks for the next try.
    static let handOversAtMost = 3

    /// How an agent that is not reached for this reason is tried again.
    init(after trouble: CatalogTrouble, on machine: CatalogMachine) {
        guard machine != .thisMac else {
            self = .never

            return
        }

        switch trouble {
        case .handingOver:
            self = .afterHandOver

        case .notReached, .noReply, .noAnswer, .connectionEnded, .agentNotRunning, .agentNotStarted, .notListening, .linkFailed:
            self = .growing

        // Only the person can install or update the program there.
        case .notInstalled, .programNotFound, .tooOld, .otherVersion, .olderVersion, .refused, .unreadable:
            self = .never

        // Only the person can mend what the way to the machine waits for, and a
        // machine may ban whoever keeps asking.
        case .needsThePerson:
            self = .never
        }
    }

    /// The wait before the try after `tries` tries in a row: half a second, doubled
    /// for each, two minutes at most.
    static func wait(afterTries tries: Int) -> Duration {
        var wait = firstWait

        for _ in 0..<max(tries, 0) {
            wait *= 2

            if wait >= longestWait {
                return longestWait
            }
        }

        return wait
    }
}
