//
//  SessionReports.swift
//  Zutto Agent
//

import ZuttoRelay

/// What the keeper keeps beside the catalog, in memory (`CatalogKeeper`): what the
/// programs in the sessions last reported and the titles, as the holders tell them
/// (`CatalogKeeper+Statuses.swift`), what runs in them while anyone subscribes
/// (`CatalogKeeper+Facts.swift`), the looks for the program each runs
/// (`CatalogKeeper+Tracking.swift`), with the waits that gather each into one event,
/// and the listed programs that come back with their tabs, which are in a file too
/// (`CatalogKeeper+Programs.swift`).
@MainActor
final class SessionReports {
    /// What programs in sessions last reported, by the session's id, bounded
    /// (`CatalogLimits.kept`).
    var statuses: [String: [CatalogProgramStatus]] = [:]

    /// The titles of the sessions' terminals, by the session's id.
    var titles: [String: String] = [:]

    /// Which Zutto's window shows each session, empty for none, by the session's
    /// id: only for holders that tell it, and only while they are watched.
    var windows: [String: String] = [:]

    /// How long no window has to have shown a session before that is told, and the
    /// waits for it, by the session's id.
    var windowPause = Duration.seconds(5)
    var windowLeaving: [String: Task<Void, Never>] = [:]

    /// What runs in sessions now, by the session's id.
    var facts: [String: CatalogFacts] = [:]

    /// The sessions whose status, or title, changed since the last `status` event.
    var statusChanged: Set<String> = []
    var titleChanged: Set<String> = []
    var windowChanged: Set<String> = []

    /// Tells the next `status` event, a moment after the first change not told: soon
    /// for a status, later for a title alone, which a shell may change at every
    /// prompt.
    var statusTelling: Task<Void, Never>?
    var statusPause = Duration.milliseconds(100)

    /// With the while a holder has a title hold before it tells it
    /// (`SessionServer.titleSettle`), a second in all from a title being set to its
    /// being told, as it was before the holder held titles.
    var titlePause = Duration.milliseconds(800)

    /// How long a subscriber's answer waits for the holders' watches to say what
    /// their programs report, so that it comes with the statuses of now: what
    /// arrives before the answer is no news to a Zutto.
    var firstReportLimit = Duration.seconds(1)

    /// The looks at what runs in the sessions, while anyone subscribes.
    let factsWatcher = SessionFactsWatcher()

    /// What tells what runs in a holder's terminal; a test hands in its own.
    var lookAtHolder: @MainActor (HolderProcess) -> CatalogFacts? = { ProcessFacts.of(holder: $0.pid) }

    /// How long after a session's directory changed the file is written, and the
    /// wait for it.
    var directoryPause = Duration.seconds(5)
    var directoryWriting: Task<Void, Never>?

    /// The listed programs the sessions run, each with what it was started with, by
    /// the session's id, as their file has them (`CatalogPlace.programs`).
    var programs: [String: [String]] = [:]

    /// The program last seen in front of a session, and whether it was one that is
    /// kept: what a process was started with is read once for it and the program it
    /// runs, not at every look.
    nonisolated struct ProgramSeen {
        var pid: Int32
        var executable: String?
        var isKept: Bool
    }

    var programsSeen: [String: ProgramSeen] = [:]

    /// How long a session's program has to be out of the terminal's foreground before
    /// it is forgotten, and the waits for it, by the session's id: longer than the
    /// last chance a line has to be typed into a new shell (`ShellTyping.lastChance`),
    /// which is at its prompt until then.
    var programPause = Duration.seconds(10)
    var programLeaving: [String: Task<Void, Never>] = [:]

    /// What tells what a process was started with; a test hands in its own.
    var argumentsOf: @MainActor (Int32) -> [String]? = { ProgramProcesses.arguments(of: $0) }

    /// What tells the program that runs in a session, and brings it back.
    var tracking: any SessionProgramTracking = ClaudeTracking()

    /// The looks for the program in each session that are on their way.
    let lookups = SessionLookups()

    /// How long after an imported session's holder listens its program is looked
    /// for: past the last chance its line is typed (5 s), and the second Claude Code
    /// takes to list itself.
    var importLookDelay = Duration.seconds(7)

    /// The listings for an import on their way (`claude_sessions`), by number,
    /// cancelled when the keeper closes.
    var listings: [Int: Task<Result<[CatalogClaudeSession], ProgramListingFailure>, Never>] = [:]
    var listingCount = 0

    /// What tells a process's parent, which says whose process tree a program is
    /// in; a test hands in its own.
    var parentProcess: @MainActor (Int32) -> Int32? = { ProcessFacts.parent(of: $0) }

    /// What tells when a process started, by the wall clock, in microseconds since
    /// 1970, or `nil` when it is gone; a test hands in its own.
    var processStarted: @MainActor (Int32) -> UInt64? = { ProgramProcesses.started($0).map(Platform.wallClockStart(of:)) }

    /// What lists the holders in the sessions' folder, whether the keeper knows them
    /// or not; a test hands in its own.
    var holdersInFolder: @MainActor (String) -> [HolderProcess]? = { ProgramProcesses.holders(inside: $0) }

    /// The directories were written with the catalog: nothing waits to be.
    func directoriesWritten() {
        directoryWriting?.cancel()
        directoryWriting = nil
    }

    /// Stops every wait and look, and ends what a look started.
    func close() {
        statusTelling?.cancel()

        for leaving in windowLeaving.values {
            leaving.cancel()
        }

        windowLeaving = [:]

        for leaving in programLeaving.values {
            leaving.cancel()
        }

        programLeaving = [:]
        factsWatcher.watch(false)
        lookups.cancelAll()

        for listing in listings.values {
            listing.cancel()
        }

        listings = [:]
    }
}
