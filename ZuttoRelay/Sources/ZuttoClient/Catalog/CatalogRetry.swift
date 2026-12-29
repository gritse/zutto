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
/// | The machine, the connection or the agent was not reached, or stopped answering | after a wait that grows from half a second to the longest the app says, two minutes unless it says another, and at once when this Mac wakes, after which the first waits stay short where the app says so (`CatalogState.quickTriesAfterWake`) |
/// | It stopped answering, and its tabs wait for it (`CatalogAction.suspected`) | at once, then as above |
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

    /// The longest wait of an app that says no other (`CatalogState.longestWait`):
    /// that of a window which runs on in the background, where nobody waits for
    /// the machine.
    static let longestWait = Duration.seconds(120)

    /// The longest wait for the first tries after this Mac woke, in an app that has
    /// such (`CatalogState.quickTriesAfterWake`): its network may be back any moment.
    static let longestAfterWake = Duration.seconds(2)

    /// For how long what was asked and not answered is asked again of a machine that
    /// is tried again by itself: after a longer while it is no longer what the
    /// person wants. Counted in the waits between the tries in a row, whatever the
    /// longest of them is.
    static let askedAgainFor = Duration.seconds(120)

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
        wait(afterTries: tries, longest: longestWait)
    }

    /// The wait before the try after `tries` tries in a row, for an app whose
    /// longest wait is this: half a second, doubled for each, and that at most. A
    /// longest wait below the first is the first.
    static func wait(afterTries tries: Int, longest: Duration) -> Duration {
        let longest = max(longest, firstWait)
        var wait = firstWait

        for _ in 0..<max(tries, 0) {
            wait *= 2

            if wait >= longest {
                return longest
            }
        }

        return wait
    }

    /// Whether what was asked is given up at the try after `tries` tries in a row:
    /// once the waits before it come to `askedAgainFor`. With waits that grow to two
    /// minutes that is the first try that waits two minutes, 127.5 s after the first;
    /// with a shorter longest wait it is as many tries later as that takes, and
    /// about two minutes all the same.
    static func givesUpWhatWasAsked(afterTries tries: Int, longest: Duration) -> Bool {
        var waited = Duration.zero

        for made in 0..<max(tries, 0) {
            waited += wait(afterTries: made, longest: longest)

            if waited >= askedAgainFor {
                return true
            }
        }

        return false
    }
}
