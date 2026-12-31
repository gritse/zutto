//
//  CatalogEventExamplesTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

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

    private static var renewing: CatalogSession {
        var session = ended

        session.endReason = .renewing

        return session
    }

    private static let events: [(json: String, event: CatalogEvent)] = [
        (
            #"{"catalog_id":"\#(CatalogSamples.catalogID)","event":"snapshot","revision":12,"sessions":[\#(s)],"statuses":{"\#(id)":[{"app":"claude","id":"","state":"working"}]},"workspaces":[\#(w)]}"#,
            .snapshot(
                CatalogSamples.catalog(revision: 12),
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
            #"{"event":"session_ended","revision":20,"session":\#(Self.renewingLine)}"#,
            .session(CatalogEvent.sessionEndedWord, renewing, revision: 20)
        ),
        (
            #"{"event":"session_restarted","revision":21,"session":\#(s)}"#,
            .session(CatalogEvent.sessionRestartedWord, CatalogSamples.session, revision: 21)
        ),
        (
            #"{"event":"session_closed","revision":22,"session":\#(s)}"#,
            .session(CatalogEvent.sessionClosedWord, CatalogSamples.session, revision: 22)
        ),
        // Splits (version 2): in a snapshot when there are any, and each change as
        // the whole split, the one taken away as it was.
        (
            #"{"catalog_id":"\#(CatalogSamples.catalogID)","event":"snapshot","revision":12,"sessions":[\#(s)],"splits":[\#(CatalogSamples.splitLine)],"statuses":{},"workspaces":[\#(w)]}"#,
            .snapshot(Self.catalogWithASplit)
        ),
        (
            #"{"event":"split_changed","revision":23,"split":\#(CatalogSamples.splitLine)}"#,
            .split(CatalogEvent.splitChangedWord, CatalogSamples.split, revision: 23)
        ),
        (
            #"{"event":"split_removed","revision":24,"split":\#(CatalogSamples.splitLine)}"#,
            .split(CatalogEvent.splitRemovedWord, CatalogSamples.split, revision: 24)
        ),
        // Folders (version 4): in a snapshot when there are any, with the one order of
        // workspaces and folders, each change as the whole folder, with the folder it is
        // in, the one closed as it was, and a workspace with its folder.
        (
            #"{"catalog_id":"\#(CatalogSamples.catalogID)","event":"snapshot","folders":[\#(CatalogSamples.folderLine),\#(CatalogSamples.innerFolderLine)],"order":\#(CatalogSamples.orderLine),"revision":12,"sessions":[\#(s)],"statuses":{},"workspaces":[\#(CatalogSamples.workspaceInFolderLine)]}"#,
            .snapshot(CatalogSamples.catalogWithFolders(revision: 12))
        ),
        (
            #"{"event":"folder_added","folder":\#(CatalogSamples.innerFolderLine),"index":0,"revision":25}"#,
            .folder(CatalogEvent.folderAddedWord, CatalogSamples.innerFolder, at: 0, revision: 25)
        ),
        (
            #"{"event":"folder_moved","folder":\#(CatalogSamples.innerFolderLine),"index":1,"revision":27}"#,
            .folder(CatalogEvent.folderMovedWord, CatalogSamples.innerFolder, at: 1, revision: 27)
        ),
        (
            #"{"event":"folder_closed","folder":\#(CatalogSamples.innerFolderLine),"revision":28}"#,
            .folder(CatalogEvent.folderClosedWord, CatalogSamples.innerFolder, revision: 28)
        ),
        (
            #"{"event":"folder_added","folder":\#(CatalogSamples.folderLine),"index":0,"revision":25}"#,
            .folder(CatalogEvent.folderAddedWord, CatalogSamples.folder, at: 0, revision: 25)
        ),
        (
            #"{"event":"folder_changed","folder":\#(CatalogSamples.folderLine),"revision":26}"#,
            .folder(CatalogEvent.folderChangedWord, CatalogSamples.folder, revision: 26)
        ),
        (
            #"{"event":"folder_moved","folder":\#(CatalogSamples.folderLine),"index":1,"revision":27}"#,
            .folder(CatalogEvent.folderMovedWord, CatalogSamples.folder, at: 1, revision: 27)
        ),
        (
            #"{"event":"folder_closed","folder":\#(CatalogSamples.folderLine),"revision":28}"#,
            .folder(CatalogEvent.folderClosedWord, CatalogSamples.folder, revision: 28)
        ),
        (
            #"{"event":"workspace_added","index":0,"revision":29,"workspace":\#(CatalogSamples.workspaceInFolderLine)}"#,
            .workspace(CatalogEvent.workspaceAddedWord, CatalogSamples.workspaceInFolder, at: 0, revision: 29)
        ),
        (
            #"{"event":"workspace_moved","index":2,"revision":30,"workspace":\#(CatalogSamples.workspaceInFolderLine)}"#,
            .workspace(CatalogEvent.workspaceMovedWord, CatalogSamples.workspaceInFolder, at: 2, revision: 30)
        ),
        (#"{"event":"retiring"}"#, .retiring),
        (
            #"{"event":"facts","facts":{"\#(id)":{"at_prompt":false,"directory":"/tmp","executable":"/bin/sleep","pid":4321}}}"#,
            .facts([id: CatalogFacts(directory: "/tmp", executable: "/bin/sleep", pid: 4321, atPrompt: false)])
        ),
        (
            #"{"event":"facts","facts":{"\#(id)":{"at_prompt":true,"directory":"/Users/me/work","executable":"/bin/zsh","outdated":true,"pid":4321}}}"#,
            .facts([id: CatalogFacts(directory: "/Users/me/work", executable: "/bin/zsh", pid: 4321, atPrompt: true, outdated: true)])
        ),
        (
            #"{"event":"status","statuses":{"\#(id)":[{"app":"claude","id":"","state":"done"}]}}"#,
            .status([id: [CatalogProgramStatus(id: "", state: "done", app: "claude")]])
        ),
        (#"{"event":"status","statuses":{"\#(id)":[]}}"#, .status([id: []])),
        // How far a subscriber heard with it, from 0.1.12.
        (#"{"event":"status","mark":"r-118","statuses":{"\#(id)":[]}}"#, marked("r-118", .status([id: []]))),
        // When each state of a record last began (0.1.9), in milliseconds since 1970,
        // left out of a record whose holder said no time.
        (
            #"{"event":"status","statuses":{"\#(id)":[{"app":"claude","entered":{"done":1798113600000,"idle":1798113900000,"working":1798113000000},"id":"","state":"idle"},{"id":"task/1","state":"done"}]}}"#,
            .status([id: [idleWithTimes, CatalogProgramStatus(id: "task/1", state: "done")]])
        ),
        (
            #"{"catalog_id":"\#(CatalogSamples.catalogID)","event":"snapshot","revision":12,"sessions":[\#(s)],"statuses":{"\#(id)":[{"app":"claude","entered":{"done":1798113600000,"idle":1798113900000,"working":1798113000000},"id":"","state":"idle"}]},"workspaces":[\#(w)]}"#,
            .snapshot(CatalogSamples.catalog(revision: 12), statuses: [id: [idleWithTimes]])
        ),
        (
            #"{"event":"status","statuses":{"\#(id)":[]},"titles":{"\#(id)":"vim"}}"#,
            .status([id: []], titles: [id: "vim"])
        ),
        (#"{"event":"status","statuses":{},"windows":{"\#(id)":""}}"#, .status([:], windows: [id: ""])),
        (#"{"event":"status","statuses":{},"windows":{"\#(id)":"H"}}"#, .status([:], windows: [id: "H"])),
    ]

    /// A record that was working, then done, and is idle now, with when each began.
    private static let idleWithTimes = CatalogProgramStatus(
        id: "",
        state: "idle",
        app: "claude",
        entered: ["working": 1_798_113_000_000, "done": 1_798_113_600_000, "idle": 1_798_113_900_000]
    )

    /// The sample catalog with the sample split, at revision 12.
    private static var catalogWithASplit: Catalog {
        var catalog = CatalogSamples.catalog(revision: 12)

        catalog.splits = [CatalogSamples.split]

        return catalog
    }

    /// The session's line, ended by an agent that starts it again at once (0.1.4).
    private static let renewingLine = s
        .replacingOccurrences(of: #""id":"\#(id)""#, with: #""end_reason":"renewing","id":"\#(id)""#)
        .replacingOccurrences(of: "running", with: "ended")

    @Test(arguments: events.indices)
    func eventIsReadAndWrittenAsDocumented(index: Int) {
        let (json, event) = Self.events[index]

        #expect(CatalogSamples.read(CatalogEvent.self, json) == event)
        #expect(CatalogSamples.line(event) == json)
    }

    // MARK: When a state began

    private static func status(_ record: String) -> CatalogEvent? {
        CatalogSamples.read(CatalogEvent.self, #"{"event":"status","statuses":{"\#(id)":[\#(record)]}}"#)
    }

    /// A record of an agent from before the times, and one whose holder said none.
    @Test func recordWithoutTimesIsReadAsHavingNone() {
        let record = CatalogProgramStatus(id: "", state: "working", app: "claude")

        #expect(Self.status(#"{"app":"claude","id":"","state":"working"}"#) == CatalogEvent.status([Self.id: [record]]))
        #expect(record.entered == nil)
    }

    @Test func recordWithAFieldThisBuildDoesNotKnowIsReadWithItsTimes() {
        let event = Self.status(#"{"entered":{"working":1000},"history":[{"at":5,"state":"idle"}],"id":"","state":"working"}"#)

        #expect(event == CatalogEvent.status([Self.id: [CatalogProgramStatus(id: "", state: "working", entered: ["working": 1000])]]))
    }

    /// What an agent says is read as it says it, a state's name this build does not
    /// know and a time that is none too, as a record's `state` is: what is read from
    /// the times leaves those out (`CatalogLimits.kept`, as the agent does for what a
    /// holder says).
    @Test func timesOfAnUnknownStateAndTimesThatAreNoneAreReadAsSaid() {
        let event = Self.status(#"{"entered":{"done":0,"error":-5,"paused":1500,"working":1000},"id":"","state":"working"}"#)
        let said = ["done": 0, "error": -5, "paused": 1500, "working": 1000]
        let record = CatalogProgramStatus(id: "", state: "working", entered: said)

        #expect(event == CatalogEvent.status([Self.id: [record]]))
        #expect(CatalogLimits.kept([record]) == [CatalogProgramStatus(id: "", state: "working", entered: ["working": 1000])])
    }

    /// The times are an object of whole numbers for good: a line with anything else
    /// there cannot be read.
    @Test(arguments: [#"{"working":"1000"}"#, #"{"working":1000.5}"#, #"[1000]"#, "1000"])
    func timesThatAreNoObjectOfWholeNumbersCannotBeRead(entered: String) {
        #expect(Self.status(#"{"entered":\#(entered),"id":"","state":"working"}"#) == nil)
    }

    private static func marked(_ mark: String, _ event: CatalogEvent) -> CatalogEvent {
        var event = event

        event.mark = mark

        return event
    }
}
