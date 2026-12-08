//
//  CatalogReconcilerVerdictTests.swift
//  HangarTests
//

import Testing
@testable import Hangar
@testable import HangarRelay

/// The reconciler's table, row by row, as values: what becomes of one socket's
/// session, holder and file.
struct CatalogReconcilerVerdictTests {
    private typealias R = CatalogReconciler

    private static let entries: [R.Entry] = [.none, .running, .runningUnfiled, .ended]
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
        for entry: R.Entry in [.running, .runningUnfiled] {
            #expect(Self.verdict(entry, .young) == .adopt)
            #expect(Self.verdict(entry, .settled) == .adopt)
        }
    }

    @Test func sessionThatRunsWithoutAHolderEndsUnlessAnotherServesItsSocket() {
        #expect(Self.verdict(.running, .none, .none) == .endSession)
        #expect(Self.verdict(.running, .none, .young) == .endSession)
        #expect(Self.verdict(.running, .none, .stale) == .endSession)
        #expect(Self.verdict(.running, .none, .inUse) == .leave)
    }

    /// Nothing starts an unfiled session again: it goes.
    @Test func unfiledSessionWithoutAHolderIsClosedUnlessAnotherServesItsSocket() {
        #expect(Self.verdict(.runningUnfiled, .none, .none) == .closeSession)
        #expect(Self.verdict(.runningUnfiled, .none, .young) == .closeSession)
        #expect(Self.verdict(.runningUnfiled, .none, .stale) == .closeSession)
        #expect(Self.verdict(.runningUnfiled, .none, .inUse) == .leave)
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
        var unfiled = session
        var ended = session

        unfiled.workspace = nil
        ended.state = .ended

        #expect(R.entry(nil) == .none)
        #expect(R.entry(session) == .running)
        #expect(R.entry(unfiled) == .runningUnfiled)
        #expect(R.entry(ended) == .ended)
    }
}
