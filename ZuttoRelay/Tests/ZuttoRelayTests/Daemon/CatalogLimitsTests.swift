//
//  CatalogLimitsTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What a Zutto may put into the catalog: over a limit, a request does not fit it,
/// and changes nothing.
struct CatalogLimitsTests {
    private typealias T = CatalogBench

    private static let long = String(repeating: "é", count: CatalogLimits.textBytes / 2 + 1)

    @Test(arguments: [
        CatalogRequest.create(id: 1, CatalogWorkspace(id: T.new, number: 3, name: long)),
        CatalogRequest.rename(id: 1, workspace: T.a, to: long),
        CatalogRequest.set(id: 1, workspace: T.a, icon: long),
        CatalogRequest.set(id: 1, workspace: T.a, color: long),
        CatalogRequest.rename(id: 1, workspace: T.a, session: T.a1, to: long),
        CatalogRequest.create(id: 1, session: T.new, in: T.a, directory: "/" + String(repeating: "d", count: CatalogLimits.directoryBytes)),
        CatalogRequest.create(id: 1, folder: CatalogFolder(id: T.new, name: long)),
        CatalogRequest.rename(id: 1, folder: T.f, to: long),
    ])
    func textOverItsLimitDoesNotFitTheCatalog(request: CatalogRequest) {
        let (catalog, reply, events) = T.applying(request, to: T.withFolders)

        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(catalog == T.withFolders)
        #expect(events.isEmpty)
    }

    @Test func textAtItsLimitFits() {
        let name = String(repeating: "n", count: CatalogLimits.textBytes)

        #expect(T.applying(.rename(id: 1, workspace: T.a, to: name)).catalog.workspace(T.a)?.name == name)
        #expect(T.applying(.rename(id: 1, folder: T.f, to: name), to: T.withFolders).catalog.folder(T.f)?.name == name)
    }

    @Test func workspaceOverTheMostIsRefusedAndOneThatIsThereIsStillDone() {
        var catalog = Catalog(id: T.new)

        for number in 0..<CatalogLimits.workspaces {
            _ = catalog.apply(.create(id: 1, CatalogWorkspace(id: UUID().uuidString, number: number)), socketFolder: T.folder)
        }

        let full = catalog
        let reply = catalog.apply(.create(id: 2, CatalogWorkspace(id: T.a, number: 1)), socketFolder: T.folder).reply
        let again = catalog.apply(.create(id: 3, full.workspaces[0]), socketFolder: T.folder).reply

        #expect(full.workspaces.count == CatalogLimits.workspaces)
        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(again == .done(id: 3, revision: full.revision))
        #expect(catalog == full)
    }

    @Test func sessionOverTheMostIsRefused() {
        var catalog = T.start

        while catalog.sessions.count < CatalogLimits.sessions {
            _ = catalog.apply(.create(id: 1, session: UUID().uuidString, in: T.b), socketFolder: T.folder)
        }

        let full = catalog
        let reply = catalog.apply(.create(id: 2, session: T.new, in: T.a), socketFolder: T.folder).reply

        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(catalog == full)
    }

    /// A program with many tasks at work has its own record, the one without an id,
    /// anywhere in the list, last when it was updated last: every record is kept, and
    /// its id whole. Claude Code's ids of its agents have 17 characters.
    @Test func recordsOfAProgramWithManyTasksAreAllKept() {
        let tasks = (0..<CatalogLimits.statusRecords - 1).map { number in
            CatalogProgramStatus(id: "ae26da2f9bcb7eb\(number + 10)", state: "working", app: "claude-code")
        }
        let program = CatalogProgramStatus(id: "", state: "working", app: "claude-code")

        #expect(CatalogLimits.kept(tasks + [program]) == tasks + [program])
        #expect(CatalogLimits.kept([program] + tasks) == [program] + tasks)
    }

    /// Of more records than are kept, the ones updated longest ago go, which a
    /// terminal lists first, as the status protocol has it.
    @Test func recordsUpdatedLongestAgoGoFirst() {
        let records = (0..<CatalogLimits.statusRecords + 3).map { CatalogProgramStatus(id: "\($0)", state: "working") }

        #expect(CatalogLimits.kept(records) == Array(records[3...]))
    }

    /// The protocol's longest `id` and `app` are kept whole.
    @Test func longestIdAndAppAreKeptWhole() {
        let id = Array(repeating: String(repeating: "i", count: 31), count: 4).joined(separator: "/") + "x"
        let record = CatalogProgramStatus(id: id, state: "working", app: String(repeating: "a", count: 32))

        #expect(id.utf8.count == CatalogLimits.statusIDBytes)
        #expect(CatalogLimits.kept([record]) == [record])
    }

    /// What a program reports is kept bounded, whatever a holder says: so many
    /// records, words so long, no control characters; a title is cut at a character.
    @Test func reportsAreKeptBounded() {
        let long = String(repeating: "x\"\\\u{1B}", count: 200)
        let records = (0..<100).map { CatalogProgramStatus(id: "\($0)" + long, state: long, app: long) }
        let kept = CatalogLimits.kept(records)

        #expect(kept.count == CatalogLimits.statusRecords)
        #expect(kept.allSatisfy { $0.id.utf8.count == CatalogLimits.statusIDBytes && $0.app?.utf8.count == CatalogLimits.statusAppBytes })
        #expect(kept.allSatisfy { $0.state == String(repeating: "x", count: CatalogLimits.statusTextBytes) })
        #expect(kept.allSatisfy { !($0.id + ($0.app ?? "")).contains { $0 == "\"" || $0 == "\\" } })
        #expect(CatalogLimits.kept("vim\u{1B}[31m\u{07}", bytes: 256) == "vim[31m")
        #expect(CatalogLimits.kept(String(repeating: "é", count: 200), bytes: 256) == String(repeating: "é", count: 128))
        #expect(CatalogLimits.kept(CatalogFacts(directory: "/" + String(repeating: "d", count: 1100), executable: "/bin/sleep")).directory == nil)
        #expect(CatalogLimits.kept(CatalogFacts(executable: "/bin/zsh", outdated: true)).outdated == true)
    }

    /// Of the times a record's states began, those of the states this build knows
    /// are kept, each after 1970: at most five, whatever a holder says, and none
    /// where nothing is left, so that the field is left out.
    @Test func timesOfKnownStatesAfter1970AreKept() {
        let times = ["idle": 1, "working": 2, "done": 3, "blocked": 4, "error": Int.max]
        var said = times

        said["paused"] = 5
        said[String(repeating: "x", count: 100)] = 6

        let records = [
            CatalogProgramStatus(id: "", state: "working", app: "claude", entered: said),
            CatalogProgramStatus(id: "a", state: "done", entered: ["done": 0, "working": -1, "paused": 7]),
            CatalogProgramStatus(id: "b", state: "idle", entered: [:]),
            CatalogProgramStatus(id: "c", state: "paused", entered: ["working": 8]),
        ]

        #expect(CatalogLimits.kept(records) == [
            CatalogProgramStatus(id: "", state: "working", app: "claude", entered: times),
            CatalogProgramStatus(id: "a", state: "done"),
            CatalogProgramStatus(id: "b", state: "idle"),
            CatalogProgramStatus(id: "c", state: "paused", entered: ["working": 8]),
        ])
        #expect(!CatalogSamples.line(CatalogEvent.status(["s": CatalogLimits.kept(Array(records[1...2]))])).contains("entered"))
    }

    /// The fullest catalog, with every session's title at its longest, as quotes that
    /// are written twice, the most records a session, each at its longest, in which
    /// quotes are not kept, with a time of the most digits for every state,
    /// every session a pane of a split, and the most folders, each in the one before,
    /// with every workspace in one, fits the line its snapshot goes in.
    @Test func fullestSnapshotFitsItsLine() {
        let text = String(repeating: "\"", count: CatalogLimits.textBytes)
        let directory = "/" + String(repeating: "d", count: CatalogLimits.directoryBytes - 1)
        var folders = (0..<CatalogLimits.folders).map { _ in
            CatalogFolder(id: UUID().uuidString, name: text)
        }

        for index in folders.indices.dropFirst() {
            folders[index].folder = folders[index - 1].id
        }

        let workspaces = (0..<CatalogLimits.workspaces).map { index in
            CatalogWorkspace(id: UUID().uuidString, number: index, name: text, icon: text, color: text, folder: folders[index % folders.count].id)
        }
        let sessions = (0..<CatalogLimits.sessions).map { index in
            let id = UUID().uuidString

            // A socket's path is at most 104 bytes.
            return CatalogSession(
                id: id,
                socket: "/var/folders/xy/" + String(repeating: "z", count: 28) + "/T/zutto-debug/" + id,
                workspace: workspaces[index % workspaces.count].id,
                name: text,
                directory: directory,
                claude: CatalogClaude(id: UUID().uuidString, name: text),
                state: .ended,
                endReason: .lost
            )
        }
        let splits = stride(from: 0, to: sessions.count, by: 2).map { index in
            CatalogSplit(
                id: UUID().uuidString,
                layout: .split(axis: .horizontal, ratio: 0.123, first: .pane(session: sessions[index].id), second: .pane(session: sessions[index + 1].id))
            )
        }
        let catalog = Catalog(id: UUID().uuidString, revision: Int.max, workspaces: workspaces, sessions: sessions, splits: splits, folders: folders)
        let word = String(repeating: "\"x", count: 200)
        let entered = ["idle": Int.max, "working": .max, "done": .max, "blocked": .max, "error": .max, "paused": .max]
        let records = CatalogLimits.kept((0..<100).map { _ in CatalogProgramStatus(id: word, state: word, app: word, entered: entered) })
        let statuses = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, records) })
        let titles = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, CatalogLimits.kept(text, bytes: CatalogLimits.titleBytes)) })
        let line = CatalogSamples.line(CatalogEvent.snapshot(catalog, statuses: statuses, titles: titles))

        #expect(records.count == CatalogLimits.statusRecords)
        #expect(records.allSatisfy { $0.entered?.count == 5 })
        #expect(line.utf8.count < DaemonLineReader.longLength)
    }

    /// The fullest answer to `claude_sessions`, every field at its longest as quotes
    /// that are written twice, fits its line; more sessions than that are not listed,
    /// and one whose directory or id the catalog would not take is not either.
    @Test func fullestClaudeSessionsFitTheirLine() {
        let text = String(repeating: "\"", count: CatalogLimits.textBytes + 10)
        let directory = String(repeating: "\"", count: CatalogLimits.directoryBytes)
        let session = CatalogClaudeSession(id: UUID().uuidString, name: text, directory: directory, state: text, startedAt: Int.max, pid: Int32.max)
        let kept = (0..<CatalogLimits.claudeSessions).compactMap { _ in CatalogLimits.kept(session) }
        let line = CatalogSamples.line(CatalogReply.claudeSessions(id: Int.max, kept, revision: Int.max))

        #expect(kept.count == CatalogLimits.claudeSessions)
        #expect(kept.first?.name?.utf8.count == CatalogLimits.textBytes)
        #expect(kept.first?.state?.utf8.count == CatalogLimits.statusTextBytes)
        #expect(line.utf8.count < DaemonLineReader.longLength)

        var tooDeep = session

        tooDeep.directory = "/" + directory

        #expect(CatalogLimits.kept(tooDeep) == nil)
        #expect(CatalogLimits.kept(CatalogClaudeSession(id: "not a uuid")) == nil)
    }
}
