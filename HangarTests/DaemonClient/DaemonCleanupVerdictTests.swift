//
//  DaemonCleanupVerdictTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay

/// What becomes of an older copy of Hangar Agent, as a table: what its daemon says it
/// holds, whether its launch agent is loaded, and where it stands against the copy
/// that keeps the catalog.
struct DaemonCleanupVerdictTests {
    @Test(arguments: [
        (DaemonCleanup.Holding.sessions(2), true, DaemonCleanup.Standing.other, DaemonCleanup.Verdict.keep),
        (.sessions(1), false, .other, .keep),
        (.sessions(1), true, .retired, .keep),
        (.sessions(0), true, .other, .bootOutAndRemove),
        (.sessions(0), false, .other, .bootOutAndRemove),
        // A daemon that cannot say counts as busy.
        (.unknown, true, .other, .keep),
        (.unknown, false, .retired, .keep),
        // No daemon: one whose launch agent is loaded goes if nothing runs from it
        // after a while.
        (.noDaemon, true, .other, .bootOutAndRemoveUnlessItRuns),
        (.noDaemon, false, .other, .remove),
        // Retired: a newer copy keeps the catalog. Its launch agent goes at once,
        // its files once nothing runs from them.
        (.noDaemon, true, .retired, .bootOutAndRemove),
        (.noDaemon, false, .retired, .remove),
        // The copy that keeps the catalog stays whatever it says: with no sessions
        // of its own program, it may hold another copy's that it adopted.
        (.sessions(0), true, .keeper, .keep),
        (.noDaemon, true, .keeper, .keep),
        (.noDaemon, false, .keeper, .keep),
    ])
    func oldCopyIsKeptWhileItHoldsSessionsOrCannotSayOrKeepsTheCatalog(holding: DaemonCleanup.Holding, isLoaded: Bool, standing: DaemonCleanup.Standing, verdict: DaemonCleanup.Verdict) {
        #expect(DaemonCleanup.verdict(holding, isLoaded: isLoaded, standing: standing) == verdict)
    }

    @Test func whatTheDaemonAnswersIsWhatItHolds() {
        #expect(DaemonCleanup.holding(.success(3)) == .sessions(3))
        #expect(DaemonCleanup.holding(.failure(.notReached(reason: "no socket"))) == .noDaemon)
        // A daemon of an older version does not know the question.
        #expect(DaemonCleanup.holding(.failure(.refused(status: SessionExitStatus.usage, message: ""))) == .unknown)
        #expect(DaemonCleanup.holding(.failure(.noAnswer)) == .unknown)
        #expect(DaemonCleanup.holding(.failure(.unreadable)) == .unknown)
    }
}
