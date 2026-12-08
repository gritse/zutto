//
//  CatalogKeepingTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What the agent changes in the catalog by itself: each change counts a revision
/// and is told as an event that a subscriber follows, and what changes nothing makes
/// none.
struct CatalogKeepingTests {
    private typealias T = CatalogBench

    @Test func holdersEndKeepsTheSessionAsEndedOnce() {
        let (ended, event) = T.keeping { $0.end(session: T.a1) }

        #expect(event == .session(CatalogEvent.sessionEndedWord, T.session(T.a1, in: T.a, state: .ended), revision: 6))
        #expect(T.keeping(ended) { $0.end(session: T.a1) }.event == nil)
        #expect(T.keeping { $0.end(session: T.new) }.event == nil)
    }

    @Test func restartOfAnEndedSessionRunsItAndOfOneThatRunsDoesNothing() {
        let ended = T.keeping { $0.end(session: T.a2) }.catalog
        let (restarted, event) = T.keeping(ended) { $0.restart(session: T.a2) }

        #expect(event == .session(CatalogEvent.sessionRestartedWord, T.session(T.a2, in: T.a), revision: 7))
        #expect(restarted.session(T.a2)?.state == .running)
        #expect(T.keeping { $0.restart(session: T.a2) }.event == nil)
    }

    @Test func directoryAndClaudeCodeSessionAreSetAndWhatTheyAreAlreadyChangesNothing() {
        let claude = CatalogClaude(id: CatalogSamples.claudeID, name: "fix", configFolder: "/Users/me/.claude-work")
        let (moved, cd) = T.keeping { $0.set(directory: "/tmp", session: T.b1) }
        let (resuming, resumed) = T.keeping(moved) { $0.set(claude: claude, session: T.b1) }
        let (cleared, _) = T.keeping(resuming) { $0.set(claude: nil, session: T.b1) }

        #expect(cd?.event == CatalogEvent.sessionChangedWord)
        #expect(resumed?.session == CatalogSession(id: T.b1, socket: T.folder + "/" + T.b1, workspace: T.b, directory: "/tmp", claude: claude))
        #expect(cleared.session(T.b1)?.claude == nil)
        #expect(T.keeping(moved) { $0.set(directory: "/tmp", session: T.b1) }.event == nil)
        #expect(T.keeping { $0.set(claude: claude, session: T.new) }.event == nil)
    }

    /// A session the per-build socket's `start` made has no workspace, until a
    /// Hangar moves it into one.
    @Test func unfiledSessionIsAddedMovedIntoAWorkspaceAndClosed() {
        let (unfiled, added) = T.keeping { $0.addUnfiled(session: T.new, socketFolder: T.folder) }
        let (filed, _, moved) = T.applying(.move(id: 1, workspace: T.b, session: T.new, to: 0), to: unfiled)
        let (closed, _, _) = T.applying(.close(id: 2, session: T.new), to: unfiled)

        #expect(added == .session(CatalogEvent.sessionAddedWord, T.session(T.new, in: nil), at: 0, revision: 6))
        #expect(unfiled.sessions.last?.id == T.new)
        #expect(T.order(in: nil, unfiled) == [T.new])
        #expect(T.order(in: T.b, filed) == [T.new, T.b1])
        #expect(T.order(in: nil, filed) == [])
        #expect(moved.map(\.index) == [0])
        #expect(closed.sessions == T.start.sessions)
        #expect(T.keeping(unfiled) { $0.addUnfiled(session: T.new, socketFolder: T.folder) }.event == nil)
        #expect(T.keeping { $0.addUnfiled(session: "../agent", socketFolder: T.folder) }.event == nil)
    }

    /// An unfiled session moves among the unfiled ones when no workspace is named.
    @Test func unfiledSessionMovesAmongTheUnfiled() {
        let one = T.keeping { $0.addUnfiled(session: T.new, socketFolder: T.folder) }.catalog
        let two = T.keeping(one) { $0.addUnfiled(session: CatalogSamples.sessionID, socketFolder: T.folder) }.catalog
        var request = CatalogRequest.move(id: 1, workspace: T.a, session: CatalogSamples.sessionID, to: 0)

        request.workspace = nil

        #expect(T.order(in: nil, T.applying(request, to: two).catalog) == [CatalogSamples.sessionID, T.new])
    }

    /// One more than the catalog has room for adds nothing, as a Hangar's `create`
    /// would not fit either.
    @Test func unfiledSessionIsNotAddedToAFullCatalog() {
        var full = T.start

        while full.sessions.count < CatalogLimits.sessions {
            full.sessions.append(T.session(UUID().uuidString, in: nil))
        }

        #expect(T.keeping(full) { $0.addUnfiled(session: T.new, socketFolder: T.folder) }.event == nil)
    }

    /// An unfiled session whose holder is gone is removed, as a close would, once.
    @Test func removalOfAnUnfiledSessionClosesIt() {
        let unfiled = T.keeping { $0.addUnfiled(session: T.new, socketFolder: T.folder) }.catalog
        let (removed, event) = T.keeping(unfiled) { $0.remove(session: T.new) }

        #expect(event == .session(CatalogEvent.sessionClosedWord, T.session(T.new, in: nil), revision: 7))
        #expect(removed.sessions == T.start.sessions)
        #expect(T.keeping(removed) { $0.remove(session: T.new) }.event == nil)
    }
}
