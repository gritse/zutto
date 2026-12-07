//
//  CatalogApplyingSessionsTests.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay

/// The requests that change a session, applied to the catalog, and a holder's end:
/// what they change, the events they make, and what is refused and changes nothing.
struct CatalogApplyingSessionsTests {
    private typealias T = CatalogApplying

    @Test func createPutsTheSessionAmongThoseOfItsWorkspaceWithItsSocket() {
        let (catalog, reply, events) = T.applying(.create(id: 1, session: T.new, in: T.a, name: "build", directory: "/Users/me", at: 1))
        let new = CatalogSession(id: T.new, socket: T.folder + "/" + T.new, workspace: T.a, name: "build", directory: "/Users/me")

        #expect(T.order(in: T.a, catalog) == [T.a1, T.new, T.a2])
        #expect(catalog.sessions.map(\.id) == [T.a1, T.b1, T.new, T.a2])
        #expect(reply == .done(id: 1, revision: 6))
        #expect(events == [.session(CatalogEvent.sessionAddedWord, new, at: 1, revision: 6)])
    }

    @Test func createWithoutAPlaceGoesLastInItsWorkspace() {
        #expect(T.order(in: T.a, T.applying(.create(id: 1, session: T.new, in: T.a)).catalog) == [T.a1, T.a2, T.new])
        #expect(T.order(in: T.b, T.applying(.create(id: 1, session: T.new, in: T.b, at: 0)).catalog) == [T.new, T.b1])
    }

    @Test func createOfASessionThatIsThereIsDoneAndChangesNothing() {
        let (catalog, reply, events) = T.applying(.create(id: 1, session: T.a1, in: T.b, name: "again"))

        #expect(catalog == T.start)
        #expect(reply == .done(id: 1, revision: 5))
        #expect(events.isEmpty)
    }

    /// A session's id is its socket's name: nothing but a UUID can be one.
    @Test(arguments: ["../agent", "", CatalogApplying.new.lowercased(), "3C000000-0000-4000-8000-0000000000C3/x"])
    func createWithAnIdThatIsNoUUIDIsRefused(id: String) {
        #expect(T.applying(.create(id: 1, session: id, in: T.a)).reply.status == SessionExitStatus.usage)
    }

    @Test func createInAWorkspaceThatIsNotThereDoesNotFitAndOneWithoutAWorkspaceIsRefused() {
        var unfiled = CatalogRequest.create(id: 2, session: T.new, in: T.a)

        unfiled.workspace = nil

        #expect(T.applying(.create(id: 1, session: T.new, in: T.new)).reply == .notApplicable(id: 1, "no workspace \(T.new)"))
        #expect(T.applying(unfiled).reply.status == SessionExitStatus.usage)
    }

    @Test func renameAndSetChangeTheSessionAndWhatItIsAlreadyMakesNoEvent() {
        let claude = CatalogClaude(id: CatalogSamples.claudeID, name: "fix")
        let (renamed, _, renaming) = T.applying(.rename(id: 1, session: T.a1, to: "build"))
        let (resuming, _, setting) = T.applying(.set(id: 2, session: T.a1, claude: claude), to: renamed)
        let (cleared, _, _) = T.applying(.set(id: 3, session: T.a1, claude: nil), to: resuming)

        #expect(renaming.map(\.event) == [CatalogEvent.sessionChangedWord])
        #expect(setting == [.session(CatalogEvent.sessionChangedWord, resuming.sessions[0], revision: 7)])
        #expect(resuming.session(T.a1)?.claude == claude)
        #expect(resuming.session(T.a1)?.name == "build")
        #expect(cleared.session(T.a1)?.claude == nil)
        #expect(T.applying(.rename(id: 4, session: T.a1, to: "build"), to: renamed).events.isEmpty)
        #expect(T.applying(.set(id: 5, session: T.a1, claude: claude), to: resuming).events.isEmpty)
    }

    @Test func moveInItsWorkspaceTellsItsNewPlace() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.a, session: T.a2, to: 0))

        #expect(T.order(in: T.a, catalog) == [T.a2, T.a1])
        #expect(events == [.session(CatalogEvent.sessionMovedWord, T.session(T.a2, in: T.a), at: 0, revision: 6)])
        #expect(T.applying(.move(id: 2, workspace: T.a, session: T.a2, to: 1)).events.isEmpty)
    }

    @Test func moveToAnotherWorkspaceTakesTheSessionThere() {
        let (catalog, _, events) = T.applying(.move(id: 1, workspace: T.b, session: T.a1, to: 1))

        #expect(T.order(in: T.a, catalog) == [T.a2])
        #expect(T.order(in: T.b, catalog) == [T.b1, T.a1])
        #expect(events == [.session(CatalogEvent.sessionMovedWord, T.session(T.a1, in: T.b), at: 1, revision: 6)])
    }

    @Test func moveToAWorkspaceThatIsNotThereDoesNotFit() {
        #expect(T.applying(.move(id: 1, workspace: T.new, session: T.a1, to: 0)).reply.status == CatalogReply.notApplicableStatus)
    }

    @Test func closeRemovesTheSessionAndOneThatIsGoneIsDone() {
        let (catalog, _, events) = T.applying(.close(id: 1, session: T.b1))
        let (again, reply, none) = T.applying(.close(id: 2, session: T.b1), to: catalog)

        #expect(T.order(in: T.b, catalog) == [])
        #expect(catalog.workspace(T.b) != nil)
        #expect(events == [.session(CatalogEvent.sessionClosedWord, T.session(T.b1, in: T.b), revision: 6)])
        #expect(again == catalog)
        #expect(reply == .done(id: 2, revision: 6))
        #expect(none.isEmpty)
    }

    @Test func changeOfASessionThatIsNotThereDoesNotFit() {
        for request in [CatalogRequest.rename(id: 1, session: T.new, to: "x"), .set(id: 1, session: T.new, claude: nil), .restart(id: 1, session: T.new)] {
            #expect(T.applying(request).reply == .notApplicable(id: 1, "no session \(T.new)"))
        }
    }

    @Test func holdersEndKeepsTheSessionAsEndedAndARestartRunsItAgain() {
        var catalog = T.start
        let ended = catalog.end(session: T.a1)
        var endedSession = T.session(T.a1, in: T.a)

        endedSession.state = .ended

        #expect(ended == .session(CatalogEvent.sessionEndedWord, endedSession, revision: 6))
        let endedAgain = catalog.end(session: T.a1)
        let endedUnknown = catalog.end(session: T.new)

        #expect(endedAgain == nil)
        #expect(endedUnknown == nil)

        let (restarted, reply, events) = T.applying(.restart(id: 1, session: T.a1, input: "claude --resume x"), to: catalog)

        #expect(reply == .done(id: 1, revision: 7))
        #expect(restarted.session(T.a1)?.state == .running)
        #expect(events.map(\.event) == [CatalogEvent.sessionChangedWord])
        #expect(T.applying(.restart(id: 2, session: T.a1), to: restarted).reply == .notApplicable(id: 2, "session \(T.a1) has not ended"))
    }
}
