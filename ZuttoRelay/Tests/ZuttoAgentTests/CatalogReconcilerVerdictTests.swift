//
//  CatalogReconcilerVerdictTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay

/// The reconciler's table, row by row, as values: what becomes of one socket's
/// session, holder and file.
struct CatalogReconcilerVerdictTests {
    private typealias R = CatalogReconciler

    private static let entries: [R.Entry] = [.none, .running, .ended]
    private static let files: [R.SocketFile] = [.none, .young, .inUse, .stale]

    private static func verdict(_ entry: R.Entry, _ holder: R.Holder, _ file: R.SocketFile = .inUse, withoutFile: Bool = false) -> R.Verdict {
        R.verdict(entry, holder, file: file, startedWithoutFile: withoutFile)
    }

    @Test func holderBeingStartedIsLeftWhateverTheCatalogHas() {
        for entry in Self.entries {
            for file in Self.files {
                #expect(Self.verdict(entry, .starting, file) == .leave)
            }
        }
    }

    /// A look while a close's SIGTERM is under way neither ends the holder again,
    /// nor takes it for one the catalog does not have, nor restarts its session.
    @Test func holderBeingEndedIsLeftWhateverTheCatalogHas() {
        for entry in Self.entries {
            for file in Self.files {
                #expect(Self.verdict(entry, .ending, file) == .leave)
                #expect(Self.verdict(entry, .ending, file, withoutFile: true) == .leave)
            }
        }
    }

    @Test func holderOfASessionThatRunsIsAdoptedYoungOrSettled() {
        #expect(Self.verdict(.running, .young) == .adopt)
        #expect(Self.verdict(.running, .settled) == .adopt)
    }

    @Test func sessionThatRunsWithoutAHolderEndsUnlessAnotherServesItsSocket() {
        #expect(Self.verdict(.running, .none, .none) == .endSession)
        #expect(Self.verdict(.running, .none, .young) == .endSession)
        #expect(Self.verdict(.running, .none, .stale) == .endSession)
        #expect(Self.verdict(.running, .none, .inUse) == .leave)
    }

    @Test func endedSessionWhoseHolderRunsRunsAgainOnceTheHolderIsSettled() {
        #expect(Self.verdict(.ended, .settled) == .restartSession)
        #expect(Self.verdict(.ended, .young) == .leave)
        #expect(Self.verdict(.ended, .none, .stale) == .leave)
    }

    @Test func holderThatNoSessionHasIsEndedOnceSettled() {
        #expect(Self.verdict(.none, .settled) == .endHolder)
        #expect(Self.verdict(.none, .young) == .leave)
        #expect(Self.verdict(.none, .none, .stale) == .leave)
    }

    /// A catalog that started without a file ends nothing it does not have.
    @Test func holderThatNoSessionHasIsSparedWhenTheCatalogStartedWithoutAFile() {
        #expect(Self.verdict(.none, .settled, withoutFile: true) == .spareHolder)
        #expect(Self.verdict(.running, .none, .none, withoutFile: true) == .endSession)
    }

    @Test func socketIsRemovedOnlyWhenStaleWithNoHolder() {
        for file in Self.files {
            #expect(R.removesSocket(.none, file: file) == (file == .stale))

            for holder: R.Holder in [.starting, .ending, .young, .settled] {
                #expect(!R.removesSocket(holder, file: file))
            }
        }
    }

    @Test func entryIsReadFromTheSession() {
        let session = CatalogSession(id: "A", socket: "/s/A", workspace: "W")
        var ended = session

        ended.state = .ended

        #expect(R.entry(nil) == .none)
        #expect(R.entry(session) == .running)
        #expect(R.entry(ended) == .ended)
    }

    /// Whose a holder is, row by row: another copy's that the catalog does not
    /// have is left while its copy's daemon answers, and ended (as one that no
    /// session has) once none does; one of no copy, as the agent inside an app's,
    /// never.
    @Test(arguments: [
        (isOwn: true, copy: nil, isFiled: false, answers: false, isTheAgents: true),
        (isOwn: true, copy: nil, isFiled: true, answers: true, isTheAgents: true),
        (isOwn: false, copy: "B", isFiled: true, answers: true, isTheAgents: true),
        (isOwn: false, copy: "B", isFiled: false, answers: true, isTheAgents: false),
        (isOwn: false, copy: "B", isFiled: false, answers: false, isTheAgents: true),
        (isOwn: false, copy: nil, isFiled: false, answers: false, isTheAgents: false),
        (isOwn: false, copy: nil, isFiled: true, answers: false, isTheAgents: false),
    ] as [(isOwn: Bool, copy: String?, isFiled: Bool, answers: Bool, isTheAgents: Bool)])
    func holderIsTheAgentsByItsCopyAndItsCopysDaemon(row: (isOwn: Bool, copy: String?, isFiled: Bool, answers: Bool, isTheAgents: Bool)) {
        var asked: [String] = []
        let isTheAgents = R.isTheAgents(isOwn: row.isOwn, copy: row.copy, isFiled: row.isFiled) { build in
            asked.append(build)

            return row.answers
        }

        #expect(isTheAgents == row.isTheAgents)
        // Only another copy's holder that the catalog does not have asks.
        #expect(asked == (!row.isOwn && !row.isFiled ? row.copy.map { [$0] } ?? [] : []))
    }
}
