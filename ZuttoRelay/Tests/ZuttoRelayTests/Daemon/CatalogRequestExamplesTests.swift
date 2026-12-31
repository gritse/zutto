//
//  CatalogRequestExamplesTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The requests and replies of the catalog's protocol as they are written. Each text
/// here is read as the value beside it, and is what that value is written as, byte
/// for byte: these lines keep their meaning for good.
struct CatalogRequestExamplesTests {
    private static let w = CatalogSamples.workspaceID
    private static let s = CatalogSamples.sessionID
    private static let k = CatalogSamples.catalogID
    private static let c = "5d6e7f80-1111-4222-8333-944455556666"
    private static let f = CatalogSamples.folderID

    /// Colors as a window's `restyle` carries them: a foreground of `#a0b0c0`, a
    /// background of `#102030`, the 16 colors all `#cc0000`, and a cursor of `#ff0000`.
    private static let colors = #"{"background":{"blue":12336,"green":8224,"red":4112},"cursor":{"blue":0,"green":0,"red":65535},"#
        + #""foreground":{"blue":49344,"green":45232,"red":41120},"palette":["#
        + [String](repeating: #"{"blue":0,"green":0,"red":52428}"#, count: 16).joined(separator: ",")
        + "]}"

    private static var windowColors: WindowColors {
        WindowColors(
            foreground: WindowColor(red8: 0xA0, green8: 0xB0, blue8: 0xC0),
            background: WindowColor(red8: 0x10, green8: 0x20, blue8: 0x30),
            palette: [WindowColor](repeating: WindowColor(red8: 0xCC, green8: 0, blue8: 0), count: 16),
            cursor: WindowColor(red8: 0xFF, green8: 0, blue8: 0)
        )
    }

    private static let requests: [(json: String, request: CatalogRequest)] = [
        // Version 4 (0.1.6) is the least this build speaks.
        (#"{"ask":"hello","min_version":4,"version":4}"#, .hello()),
        (#"{"ask":"list","id":1}"#, .list(id: 1)),
        (#"{"ask":"subscribe","id":2,"since":0}"#, .subscribe(id: 2, since: 0)),
        (#"{"ask":"subscribe","catalog_id":"\#(k)","id":2,"since":12}"#, .subscribe(id: 2, since: 12, catalog: k)),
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
        (#"{"ask":"set","color":"red","id":8,"workspace":"\#(w)"}"#, .set(id: 8, workspace: w, color: "red")),
        (#"{"ask":"move","id":10,"index":2,"workspace":"\#(w)"}"#, .move(id: 10, workspace: w, to: 2)),
        (#"{"ask":"move","id":11,"index":0,"session":"\#(s)","workspace":"\#(w)"}"#, .move(id: 11, workspace: w, session: s, to: 0)),
        (#"{"ask":"close","id":12,"workspace":"\#(w)"}"#, .close(id: 12, workspace: w)),
        (#"{"ask":"close","id":13,"session":"\#(s)"}"#, .close(id: 13, session: s)),
        (#"{"ask":"close","id":9,"only_if_empty":true,"workspace":"\#(w)"}"#, .close(id: 9, workspace: w, onlyIfEmpty: true)),
        (#"{"ask":"restart","id":14,"session":"\#(s)"}"#, .restart(id: 14, session: s)),
        // The sessions from before an update, from 0.1.4: it names nothing.
        (#"{"ask":"restart","id":7,"outdated":true}"#, .restartOutdated(id: 7)),
        (#"{"ask":"ping","id":15}"#, .ping(id: 15)),
        // A client's own asks take ids below 1, as a window's heartbeat does.
        (#"{"ask":"ping","id":-1}"#, .ping(id: -1)),
        (#"{"ask":"end","id":16,"session":"\#(s)"}"#, .end(id: 16, session: s)),
        (#"{"all":true,"ask":"end","id":17}"#, .end(id: 17, all: true)),
        (#"{"agent":8,"ask":"retire","id":18}"#, .retire(id: 18, agent: 8)),
        (#"{"agent":8,"ask":"retire","id":19,"installed":1765158720123456}"#, .retire(id: 19, agent: 8, installed: 1765158720123456)),
        (#"{"ask":"settings","id":-2,"settings":{"resume_claude":false}}"#, .settings(id: -2, CatalogSettings(resumeClaude: false))),
        (#"{"ask":"settings","id":20,"settings":{}}"#, .settings(id: 20, CatalogSettings())),
        // Whether shells are started with the script that names their tabs, from 0.1.8.
        (#"{"ask":"settings","id":-2,"settings":{"resume_claude":true,"shell_integration":"none"}}"#, .settings(id: -2, CatalogSettings(resumeClaude: true, shellIntegration: "none"))),
        (#"{"ask":"settings","id":-2,"settings":{"shell_integration":"detect"}}"#, .settings(id: -2, CatalogSettings(shellIntegration: "detect"))),
        // The programs that come back with their tabs, from 0.1.9: an empty list is none.
        (#"{"ask":"settings","id":-2,"settings":{"restore_programs":["lazygit","btop"],"resume_claude":true}}"#, .settings(id: -2, CatalogSettings(resumeClaude: true, restorePrograms: ["lazygit", "btop"]))),
        (#"{"ask":"settings","id":-2,"settings":{"restore_programs":[]}}"#, .settings(id: -2, CatalogSettings(restorePrograms: []))),
        // The colors in effect: this Mac's Zutto tells them beside its settings, a
        // Zutto on another Mac them alone.
        (#"{"ask":"settings","id":-2,"settings":{"colors":\#(colors),"resume_claude":true}}"#, .settings(id: -2, CatalogSettings(resumeClaude: true, colors: windowColors))),
        (#"{"ask":"settings","id":-2,"settings":{"colors":\#(colors)}}"#, .settings(id: -2, CatalogSettings(colors: windowColors))),
        (#"{"ask":"claude_sessions","id":21}"#, .claudeSessions(id: 21)),
        (
            #"{"ask":"create","claude":{"id":"\#(c)","name":"fix the build"},"directory":"/Users/me/work","id":22,"session":"\#(s)","workspace":"\#(w)"}"#,
            .create(id: 22, session: s, in: w, directory: "/Users/me/work", claude: CatalogClaude(id: c, name: "fix the build"))
        ),
        // The hand-over's hello is pinned to version 1 for good.
        (#"{"ask":"hello","min_version":1,"version":1}"#, .handoverHello),
        // A split (version 2): made or changed whole, or gone without a layout.
        (
            #"{"ask":"split","id":23,"layout":\#(CatalogSamples.layoutLine),"split":"\#(CatalogSamples.splitID)"}"#,
            .split(id: 23, split: CatalogSamples.splitID, layout: CatalogSamples.split.layout)
        ),
        (#"{"ask":"split","id":24,"split":"\#(CatalogSamples.splitID)"}"#, .split(id: 24, split: CatalogSamples.splitID, layout: nil)),
        // Folders (version 4): made, at the top level or in another, renamed, moved
        // among the workspaces and folders where it is, into another and out of one with
        // an empty parent, and closed; a workspace made in one, moved into one, out of
        // one with an empty folder, and moved where it is without one.
        (
            #"{"ask":"create","folder":"\#(CatalogSamples.innerFolderID)","id":34,"index":1,"name":"DNS","parent":"\#(f)"}"#,
            .create(id: 34, folder: CatalogSamples.innerFolder, at: 1)
        ),
        (
            #"{"ask":"move","folder":"\#(CatalogSamples.innerFolderID)","id":35,"index":0,"parent":"\#(f)"}"#,
            .move(id: 35, folder: CatalogSamples.innerFolderID, into: f, to: 0)
        ),
        (
            #"{"ask":"move","folder":"\#(CatalogSamples.innerFolderID)","id":36,"index":2,"parent":""}"#,
            .move(id: 36, folder: CatalogSamples.innerFolderID, into: nil, to: 2)
        ),
        (#"{"ask":"create","folder":"\#(f)","id":25,"name":"Infra"}"#, .create(id: 25, folder: CatalogSamples.folder)),
        (#"{"ask":"create","folder":"\#(f)","id":26,"index":0,"name":"Infra"}"#, .create(id: 26, folder: CatalogSamples.folder, at: 0)),
        (#"{"ask":"rename","folder":"\#(f)","id":27,"name":"Infrastructure"}"#, .rename(id: 27, folder: f, to: "Infrastructure")),
        (#"{"ask":"move","folder":"\#(f)","id":28,"index":0}"#, .move(id: 28, folder: f, to: 0)),
        (#"{"ask":"close","folder":"\#(f)","id":29}"#, .close(id: 29, folder: f)),
        (
            #"{"ask":"create","color":"blue","folder":"\#(f)","icon":"hammer","id":30,"name":"Work","number":3,"workspace":"\#(w)"}"#,
            .create(id: 30, CatalogSamples.workspaceInFolder)
        ),
        (#"{"ask":"move","folder":"\#(f)","id":31,"index":2,"workspace":"\#(w)"}"#, .move(id: 31, workspace: w, into: f, to: 2)),
        (#"{"ask":"move","folder":"","id":32,"index":3,"workspace":"\#(w)"}"#, .move(id: 32, workspace: w, into: nil, to: 3)),
        (#"{"ask":"move","id":33,"index":1,"workspace":"\#(w)"}"#, .move(id: 33, workspace: w, to: 1)),
        // What a phone is told, from 0.1.12: all of how it is reached and what it wants, none
        // of the states for one that wants nothing now, nothing any more, and a message at once.
        (
            #"{"ask":"push_subscribe","id":37,"push":{"address":"AAEC","delay":10,"endpoint":"https://push.zutto.sh/v1/push","key":"BAEC","name":"iPhone","phone":"\#(c)","scheme":"hpke-p384-psk","secret":"AwQF","states":["blocked"]}}"#,
            .pushSubscribe(id: 37, Self.push)
        ),
        (#"{"ask":"push_unsubscribe","id":38,"push":{"phone":"\#(c)"}}"#, .pushUnsubscribe(id: 38, phone: c)),
        // Whether somebody is at the Mac of the Zutto that says it, from 0.1.12.
        (#"{"ask":"presence","id":0,"presence":{"seconds":150,"zutto":"\#(c)"}}"#, .presence(id: 0, CatalogPresence(zutto: c, seconds: 150))),
        (#"{"ask":"presence","id":0,"presence":{"idle":12,"seconds":150,"zutto":"\#(c)"}}"#, .presence(id: 0, CatalogPresence(zutto: c, seconds: 150, idle: 12))),
        // What an app says of itself, from 0.1.12: again and again, and a last time as it goes.
        (
            #"{"ask":"client","client":{"app":"\#(c)","facts":{"dark":false,"front":true,"idle":12},"heard":{"input":"r-117","now":"r-118"},"kind":"mac","visible":["\#(s)"]},"id":0}"#,
            .client(id: 0, CatalogClient(
                app: c,
                kind: "mac",
                facts: ["idle": .secondsAgo(12), "front": .flag(true), "dark": .flag(false)],
                visible: [s],
                heard: CatalogClient.Heard(now: "r-118", input: "r-117")
            ))
        ),
        (
            #"{"ask":"client","client":{"app":"\#(c)","away":"quit","facts":{"idle":0},"kind":"mac"},"id":-3}"#,
            .client(id: -3, CatalogClient(app: c, kind: "mac", facts: ["idle": .secondsAgo(0)], away: "quit"))
        ),
        // Why messages were sent or not, from 0.1.12.
        (#"{"ask":"push_log","id":-7,"lines":200}"#, .pushLog(id: -7, lines: 200)),
        (#"{"ask":"push_test","id":39,"push":{"phone":"\#(c)"}}"#, .pushTest(id: 39, phone: c)),
    ]

    private static var push: CatalogPush {
        CatalogPush(
            phone: c,
            name: "iPhone",
            endpoint: "https://push.zutto.sh/v1/push",
            address: "AAEC",
            scheme: CatalogPush.hpkeP384,
            key: "BAEC",
            secret: "AwQF",
            states: ["blocked"],
            delay: 10
        )
    }

    /// What a phone hands over is secret, and ends in no log by being printed.
    @Test func whatAPhoneHandsOverIsNotPrinted() {
        let printed = "\(Self.push) \(String(reflecting: Self.push)) \(CatalogRequest.pushSubscribe(id: 1, Self.push))"

        for secret in ["AAEC", "BAEC", "AwQF"] {
            #expect(!printed.contains(secret))
        }
    }

    @Test(arguments: requests.indices)
    func requestIsReadAndWrittenAsDocumented(index: Int) {
        let (json, request) = Self.requests[index]

        #expect(CatalogSamples.read(CatalogRequest.self, json) == request)
        #expect(CatalogSamples.line(request) == json)
    }

    private static let replies: [(json: String, reply: CatalogReply)] = [
        (
            #"{"agent":7,"build":"bc94","catalog":{"min_version":4,"version":4},"catalog_id":"\#(k)","daemon":3,"executable":"/Users/me/Agents/bc94/Zutto Agent","installed":1765158720123456,"pid":412}"#,
            .hello(build: ProgramBuild(text: "bc94"), pid: 412, executable: "/Users/me/Agents/bc94/Zutto Agent", order: AgentOrder(number: 7, installed: 1765158720123456), catalog: k)
        ),
        (
            #"{"agent":7,"build":"7-1765158720123456","catalog":{"min_version":4,"version":4},"catalog_id":"\#(k)","daemon":3,"ends_at_logout":true,"executable":"/usr/local/bin/zutto-session","installed":1765158720123456,"pid":4021}"#,
            Self.endingAtLogout(
                .hello(build: ProgramBuild(text: "7-1765158720123456"), pid: 4021, executable: "/usr/local/bin/zutto-session", order: AgentOrder(number: 7, installed: 1765158720123456), catalog: k)
            )
        ),
        (
            #"{"agent":11,"agent_version":"0.1.7","build":"bc94","catalog":{"min_version":4,"version":4},"catalog_id":"\#(k)","daemon":3,"executable":"/usr/local/bin/zutto-session","installed":1765158720123456,"pid":412}"#,
            .hello(build: ProgramBuild(text: "bc94"), pid: 412, executable: "/usr/local/bin/zutto-session", order: AgentOrder(number: 11, installed: 1765158720123456), catalog: k, version: "0.1.7")
        ),
        (#"{"id":3,"revision":13,"status":0}"#, .done(id: 3, revision: 13)),
        (#"{"id":4,"message":"ask names no workspace, session or folder","status":64}"#, .refused(id: 4, "ask names no workspace, session or folder")),
        (#"{"id":5,"message":"no workspace \#(w)","status":65}"#, .notApplicable(id: 5, "no workspace \(w)")),
        (
            #"{"id":1,"revision":2,"sessions":[\#(CatalogSamples.sessionLine)],"status":0,"workspaces":[\#(CatalogSamples.workspaceLine)]}"#,
            .list(id: 1, CatalogSamples.catalog(revision: 2))
        ),
        (
            #"{"id":1,"revision":2,"sessions":[\#(CatalogSamples.sessionLine)],"splits":[\#(CatalogSamples.splitLine)],"status":0,"workspaces":[\#(CatalogSamples.workspaceLine)]}"#,
            .list(id: 1, Self.catalogWithASplit)
        ),
        (
            #"{"folders":[\#(CatalogSamples.folderLine),\#(CatalogSamples.innerFolderLine)],"id":1,"order":\#(CatalogSamples.orderLine),"revision":2,"sessions":[\#(CatalogSamples.sessionLine)],"status":0,"workspaces":[\#(CatalogSamples.workspaceInFolderLine)]}"#,
            .list(id: 1, CatalogSamples.catalogWithFolders(revision: 2))
        ),
        (
            #"{"claude_sessions":[{"directory":"/Users/me/work","has_conversation":true,"id":"\#(c)","name":"fix the build","pid":4242,"started_at":1765000000000,"state":"idle"}],"id":21,"revision":2,"status":0}"#,
            .claudeSessions(
                id: 21,
                [CatalogClaudeSession(id: c, name: "fix the build", directory: "/Users/me/work", state: "idle", startedAt: 1_765_000_000_000, pid: 4242, hasConversation: true)],
                revision: 2
            )
        ),
        (#"{"id":21,"message":"claude was not found on this Mac","status":69}"#, CatalogReply(id: 21, status: 69, message: "claude was not found on this Mac")),
        (#"{"id":21,"message":"claude did not list its sessions","status":75}"#, CatalogReply(id: 21, status: 75, message: "claude did not list its sessions")),
        // How the last message to a phone went, or that there was none.
        (
            #"{"id":39,"push":{"last":{"at":1798570000000,"result":"sent"}},"revision":2,"status":0}"#,
            .push(id: 39, CatalogPushReport(last: CatalogPushReport.Last(at: 1_798_570_000_000, result: "sent")), revision: 2)
        ),
        // What the agent decided about messages.
        (
            #"{"id":-7,"push":{"log":["one","two"]},"revision":2,"status":0}"#,
            .push(id: -7, CatalogPushReport(log: ["one", "two"]), revision: 2)
        ),
        (#"{"id":37,"push":{},"revision":2,"status":0}"#, .push(id: 37, CatalogPushReport(), revision: 2)),
    ]

    /// The sample catalog with the sample split, which names a session it does not
    /// have: what a line says is all that counts here.
    private static var catalogWithASplit: Catalog {
        var catalog = CatalogSamples.catalog(revision: 2)

        catalog.splits = [CatalogSamples.split]

        return catalog
    }

    /// The answer to `hello` of an agent whose sessions end at logout.
    private static func endingAtLogout(_ hello: CatalogReply) -> CatalogReply {
        var reply = hello

        reply.endsAtLogout = true

        return reply
    }

    @Test(arguments: replies.indices)
    func replyIsReadAndWrittenAsDocumented(index: Int) {
        let (json, reply) = Self.replies[index]

        #expect(CatalogSamples.read(CatalogReply.self, json) == reply)
        #expect(CatalogSamples.line(reply) == json)
    }
}
