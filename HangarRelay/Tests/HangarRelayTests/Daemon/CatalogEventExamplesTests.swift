//
//  CatalogEventExamplesTests.swift
//  HangarRelayTests
//

import Foundation
import Testing
@testable import HangarRelay

/// The events of the catalog's protocol as they are written. Each text here is read
/// as the value beside it, and is what that value is written as, byte for byte:
/// these lines keep their meaning for good.
struct CatalogEventExamplesTests {
    private static let w = CatalogSamples.workspaceLine
    private static let s = CatalogSamples.sessionLine
    private static let id = CatalogSamples.sessionID

    private static var ended: CatalogSession {
        var session = CatalogSamples.session

        session.state = .ended

        return session
    }

    private static let events: [(json: String, event: CatalogEvent)] = [
        (
            #"{"event":"snapshot","revision":12,"sessions":[\#(s)],"statuses":{"\#(id)":[{"app":"claude","id":"","state":"working"}]},"workspaces":[\#(w)]}"#,
            .snapshot(
                Catalog(revision: 12, workspaces: [CatalogSamples.workspace], sessions: [CatalogSamples.session]),
                statuses: [id: [CatalogProgramStatus(id: "", state: "working", app: "claude")]]
            )
        ),
        (
            #"{"event":"workspace_added","index":0,"revision":13,"workspace":\#(w)}"#,
            .workspace(CatalogEvent.workspaceAddedWord, CatalogSamples.workspace, at: 0, revision: 13)
        ),
        (
            #"{"event":"workspace_changed","revision":14,"workspace":\#(w)}"#,
            .workspace(CatalogEvent.workspaceChangedWord, CatalogSamples.workspace, revision: 14)
        ),
        (
            #"{"event":"workspace_moved","index":2,"revision":15,"workspace":\#(w)}"#,
            .workspace(CatalogEvent.workspaceMovedWord, CatalogSamples.workspace, at: 2, revision: 15)
        ),
        (
            #"{"event":"workspace_closed","revision":16,"workspace":\#(w)}"#,
            .workspace(CatalogEvent.workspaceClosedWord, CatalogSamples.workspace, revision: 16)
        ),
        (
            #"{"event":"session_added","index":1,"revision":17,"session":\#(s)}"#,
            .session(CatalogEvent.sessionAddedWord, CatalogSamples.session, at: 1, revision: 17)
        ),
        (
            #"{"event":"session_changed","revision":18,"session":\#(s)}"#,
            .session(CatalogEvent.sessionChangedWord, CatalogSamples.session, revision: 18)
        ),
        (
            #"{"event":"session_moved","index":0,"revision":19,"session":\#(s)}"#,
            .session(CatalogEvent.sessionMovedWord, CatalogSamples.session, at: 0, revision: 19)
        ),
        (
            #"{"event":"session_ended","revision":20,"session":\#(s.replacingOccurrences(of: "running", with: "ended"))}"#,
            .session(CatalogEvent.sessionEndedWord, ended, revision: 20)
        ),
        (
            #"{"event":"session_closed","revision":21,"session":\#(s)}"#,
            .session(CatalogEvent.sessionClosedWord, CatalogSamples.session, revision: 21)
        ),
        (#"{"event":"retiring","revision":21}"#, .retiring(revision: 21)),
        (
            #"{"event":"facts","facts":{"\#(id)":{"at_prompt":false,"directory":"/tmp","executable":"/bin/sleep","pid":4321}}}"#,
            .facts([id: CatalogFacts(directory: "/tmp", executable: "/bin/sleep", pid: 4321, atPrompt: false)])
        ),
        (
            #"{"event":"status","statuses":{"\#(id)":[{"app":"claude","id":"","state":"done"}]}}"#,
            .status([id: [CatalogProgramStatus(id: "", state: "done", app: "claude")]])
        ),
    ]

    @Test(arguments: events.indices)
    func eventIsReadAndWrittenAsDocumented(index: Int) {
        let (json, event) = Self.events[index]

        #expect(CatalogSamples.read(CatalogEvent.self, json) == event)
        #expect(CatalogSamples.line(event) == json)
    }
}
