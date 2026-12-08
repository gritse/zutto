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

    /// The sessions an older agent's per-build `start` made, which no workspace
    /// has, are taken away at once, as one revision; a catalog without them is
    /// left as it is.
    @Test func sessionsNoWorkspaceHasAreTakenAway() {
        var unfiled = T.start

        unfiled.sessions.append(T.session(T.new, in: nil))
        unfiled.sessions.insert(T.session(CatalogSamples.sessionID, in: nil), at: 0)

        var removed = unfiled
        var untouched = T.start
        let hadUnfiled = removed.removeUnfiled()
        let hadNone = !untouched.removeUnfiled()

        #expect(hadUnfiled)
        #expect(removed.sessions == T.start.sessions)
        #expect(removed.revision == unfiled.revision + 1)
        #expect(hadNone)
        #expect(untouched == T.start)
    }
}
