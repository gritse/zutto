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

        var told = T.session(T.a1, in: T.a, state: .ended)

        told.endReason = .lost

        #expect(event == .session(CatalogEvent.sessionEndedWord, told, revision: 6))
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

    /// A Claude Code session's name longer than a name may be is cut, at a
    /// character.
    @Test func claudeCodeSessionsLongNameIsCut() {
        let name = String(repeating: "é", count: 200)
        let (_, event) = T.keeping { $0.set(claude: CatalogClaude(id: CatalogSamples.claudeID, name: name), session: T.b1) }
        let kept = event?.session?.claude?.name ?? ""

        #expect(kept.utf8.count == CatalogLimits.textBytes)
        #expect(kept == String(repeating: "é", count: 128))
    }

    /// The directory a shell is in now is kept without a revision and without an
    /// event; the same one again changes nothing.
    @Test func directoryIsKeptWithoutARevision() {
        var catalog = T.start
        let kept = catalog.keep(directory: "/tmp", session: T.b1)
        let keptAgain = catalog.keep(directory: "/tmp", session: T.b1)
        let keptOfNone = catalog.keep(directory: "/tmp", session: T.new)

        #expect(kept)
        #expect(catalog.session(T.b1)?.directory == "/tmp")
        #expect(catalog.revision == T.start.revision)
        #expect(!keptAgain)
        #expect(!keptOfNone)
    }

    /// A session whose shell ended by itself is closed, as a window closes its tab.
    @Test func sessionIsClosed() {
        let (closed, event) = T.keeping { $0.close(session: T.a1) }

        #expect(event?.event == CatalogEvent.sessionClosedWord)
        #expect(closed.session(T.a1) == nil)
        #expect(T.keeping { $0.close(session: T.new) }.event == nil)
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
