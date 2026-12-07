//
//  CatalogRequestExamplesTests.swift
//  HangarRelayTests
//

import Testing
@testable import HangarRelay

/// The requests and replies of the catalog's protocol as they are written. Each text
/// here is read as the value beside it, and is what that value is written as, byte
/// for byte: these lines keep their meaning for good.
struct CatalogRequestExamplesTests {
    private static let w = CatalogSamples.workspaceID
    private static let s = CatalogSamples.sessionID
    private static let c = CatalogSamples.claudeID

    private static let requests: [(json: String, request: CatalogRequest)] = [
        (#"{"ask":"hello","min_version":1,"version":1}"#, .hello()),
        (#"{"ask":"list","id":1}"#, .list(id: 1)),
        (#"{"ask":"subscribe","id":2,"since":12}"#, .subscribe(id: 2, since: 12)),
        (
            #"{"ask":"create","color":"blue","icon":"hammer","id":3,"index":0,"name":"Work","number":3,"workspace":"\#(w)"}"#,
            .create(id: 3, CatalogSamples.workspace, at: 0)
        ),
        (
            #"{"ask":"create","directory":"/Users/me/work","id":4,"index":1,"name":"build","session":"\#(s)","workspace":"\#(w)"}"#,
            .create(id: 4, session: s, in: w, name: "build", directory: "/Users/me/work", at: 1)
        ),
        (#"{"ask":"rename","id":5,"name":"Home","workspace":"\#(w)"}"#, .rename(id: 5, workspace: w, to: "Home")),
        (#"{"ask":"rename","id":6,"session":"\#(s)"}"#, .rename(id: 6, session: s, to: nil)),
        (#"{"ask":"set","clear":["color"],"icon":"star","id":7,"workspace":"\#(w)"}"#, .set(id: 7, workspace: w, icon: "star", clear: ["color"])),
        (
            #"{"ask":"set","claude":{"config_folder":"/Users/me/.claude-work","id":"\#(c)","name":"fix the build"},"id":8,"session":"\#(s)"}"#,
            .set(id: 8, session: s, claude: CatalogClaude(id: c, name: "fix the build", configFolder: "/Users/me/.claude-work"))
        ),
        (#"{"ask":"set","clear":["claude"],"id":9,"session":"\#(s)"}"#, .set(id: 9, session: s, claude: nil)),
        (#"{"ask":"move","id":10,"index":2,"workspace":"\#(w)"}"#, .move(id: 10, workspace: w, to: 2)),
        (#"{"ask":"move","id":11,"index":0,"session":"\#(s)","workspace":"\#(w)"}"#, .move(id: 11, workspace: w, session: s, to: 0)),
        (#"{"ask":"close","id":12,"workspace":"\#(w)"}"#, .close(id: 12, workspace: w)),
        (#"{"ask":"close","id":13,"session":"\#(s)"}"#, .close(id: 13, session: s)),
        (#"{"ask":"restart","id":14,"input":"claude --resume \#(c)","session":"\#(s)"}"#, .restart(id: 14, session: s, input: "claude --resume \(c)")),
        (#"{"ask":"ping","id":15}"#, .ping(id: 15)),
        (#"{"ask":"end","id":16,"session":"\#(s)"}"#, .end(id: 16, session: s)),
        (#"{"all":true,"ask":"end","id":17}"#, .end(id: 17, all: true)),
        (#"{"agent":8,"ask":"retire","id":18}"#, .retire(id: 18, agent: 8)),
    ]

    @Test(arguments: requests.indices)
    func requestIsReadAndWrittenAsDocumented(index: Int) {
        let (json, request) = Self.requests[index]

        #expect(CatalogSamples.read(CatalogRequest.self, json) == request)
        #expect(CatalogSamples.line(request) == json)
    }

    private static let replies: [(json: String, reply: CatalogReply)] = [
        (
            #"{"agent":7,"build":"bc94","catalog":{"min_version":1,"version":1},"daemon":3,"executable":"/Users/me/Agents/bc94/Hangar Agent","pid":412}"#,
            .hello(build: ProgramBuild(text: "bc94"), pid: 412, executable: "/Users/me/Agents/bc94/Hangar Agent", agent: 7)
        ),
        (#"{"id":3,"revision":13,"status":0}"#, .done(id: 3, revision: 13)),
        (#"{"id":4,"message":"ask names no workspace and no session","status":64}"#, .refused(id: 4, "ask names no workspace and no session")),
        (#"{"id":5,"message":"no workspace \#(w)","status":65}"#, .notApplicable(id: 5, "no workspace \(w)")),
        (
            #"{"id":1,"revision":2,"sessions":[\#(CatalogSamples.sessionLine)],"status":0,"workspaces":[\#(CatalogSamples.workspaceLine)]}"#,
            .list(id: 1, Catalog(revision: 2, workspaces: [CatalogSamples.workspace], sessions: [CatalogSamples.session]))
        ),
    ]

    @Test(arguments: replies.indices)
    func replyIsReadAndWrittenAsDocumented(index: Int) {
        let (json, reply) = Self.replies[index]

        #expect(CatalogSamples.read(CatalogReply.self, json) == reply)
        #expect(CatalogSamples.line(reply) == json)
    }
}
