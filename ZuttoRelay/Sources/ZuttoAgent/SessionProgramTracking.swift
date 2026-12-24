//
//  SessionProgramTracking.swift
//  Zutto Agent
//

import ZuttoRelay

/// What tells which program runs in a session, by more than its report, and brings
/// it back in a new shell of the session: Claude Code's session (`ClaudeTracking`) is
/// the only one so far. The keeper decides when to look and writes what is found
/// (`CatalogKeeper+Tracking.swift`); it knows nothing of the program itself.
///
/// The programs a person listed to come back with their tabs are no tracker: they
/// are found by the looks at what runs in a session, with no report and nothing to
/// ask, and kept beside the catalog (`CatalogKeeper+Programs.swift`). The keeper
/// types their line where a tracker has none (`CatalogKeeper.lineThatBringsBack`).
@MainActor
protocol SessionProgramTracking: AnyObject {
    /// How long after a report the program is looked for.
    var delay: Duration { get }

    /// Whether a report has the program of a session looked for.
    ///
    /// - Parameter isNew: Whether it says other records than the session has, a
    ///   record's time among them: the same records in another order are not new.
    func asks(after records: [CatalogProgramStatus], isNew: Bool, in session: CatalogSession) -> Bool

    /// Looks for the program of a session.
    ///
    /// - Parameter look: The session as it is now, what runs in it, and whether its
    ///   program reports anything; `nil` once there is nothing to look at. A look may
    ///   be asked more than once.
    /// - Returns: The session with what was found of its program, or `nil` when
    ///   nothing changes.
    func find(looking look: @escaping @MainActor () -> TrackedSession?) async -> CatalogSession?

    /// The line a new shell of the session is typed to bring its program back, or
    /// `nil` for none.
    func resumeLine(for session: CatalogSession) async -> String?

    /// Every session of the program that runs on this Mac, in a session of the
    /// catalog or not, each with its process, for an import (`claude_sessions`).
    /// Cancelled, it ends what it started.
    func running() async -> Result<[CatalogClaudeSession], ProgramListingFailure>
}

/// A session as a tracker looks at it.
struct TrackedSession {
    var session: CatalogSession

    /// What runs in it now, or `nil` when that cannot be read.
    var facts: CatalogFacts?

    /// Whether its program reports anything.
    var isReporting: Bool
}
