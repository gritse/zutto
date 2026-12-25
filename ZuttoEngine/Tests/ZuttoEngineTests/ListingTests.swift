//
//  ListingTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol

/// What a machine's list shows, made from what its agent told, as tables: the same
/// as the Mac shows for the same catalog, which a file both read holds; and each
/// thing a screen is told of a folder, a workspace and a tab.
nonisolated struct ListingTests {
    private static let shown = ListShown(Listing.catalog, of: Listing.machine, called: Listing.name)

    private func tab(_ number: Int) throws -> TabShown {
        try #require(Self.shown?.tabs[Listing.tab(number)])
    }

    private func workspace(_ number: Int) throws -> WorkspaceShown {
        try #require(Self.shown?.shownWorkspaces[Listing.workspace(number)])
    }

    private func folder(_ number: Int) throws -> FolderShown {
        try #require(Self.shown?.folders[Listing.folder(number)])
    }

    // MARK: The same as the Mac

    /// The labels, the signals, the order and the folders, as the Mac's window makes
    /// them of the same lines (`ZuttoTests/Catalog/ListingTests.swift`).
    @Test func thePhoneSaysWhatTheMacSaysOfTheSameCatalog() throws {
        #expect(Listing.events.count == 2)
        #expect(try #require(Self.shown).listing == Listing.expected)
    }

    /// The file is what an agent sends: each line is the event again, written anew.
    @Test func theLinesAreWhatAnAgentTells() {
        let lines = Listing.events.map { String(decoding: DaemonLine.encoded($0), as: UTF8.self) }.joined()

        #expect(lines == (try? String(contentsOf: Bundle.module.url(forResource: "Listing", withExtension: nil)!.appending(path: "events.jsonl"), encoding: .utf8)))
    }

    // MARK: The list

    @Test func nothingYetIsNotEmpty() {
        #expect(ListShown(MachineCatalog(), of: Listing.machine, called: Listing.name) == nil)

        var empty = MachineCatalog()

        empty.mirror = Catalog(id: "C")

        #expect(ListShown(empty, of: Listing.machine, called: Listing.name) == ListShown(catalog: "C"))
    }

    /// What is at the top level and in each folder, in the Mac's order, folders in
    /// folders; every workspace in the list's order; and every tab.
    @Test func theItemsAreInTheMacsOrder() throws {
        let shown = try #require(Self.shown)

        #expect(shown.catalog == "CA7A1060-0000-4000-8000-000000000001")
        #expect(shown.items == [.workspace(Listing.workspace(4)), .folder(Listing.folder(1)), .folder(Listing.folder(3)), .workspace(Listing.workspace(3))])
        #expect(try folder(1).items == [.workspace(Listing.workspace(1)), .folder(Listing.folder(2))])
        #expect(try folder(2).items == [.workspace(Listing.workspace(2))])
        #expect(try folder(3).items == [])
        #expect(shown.workspaces == [4, 1, 2, 3].map(Listing.workspace))
        #expect(shown.order == [1, 2, 3, 4, 5, 6, 7, 8].map(Listing.tab))

        // The panes of a split tab are its workspace's tabs one by one.
        #expect(try workspace(4).tabs == [6, 7, 8].map(Listing.tab))
        #expect(try workspace(1).tabs == [1, 2, 3].map(Listing.tab))
        #expect(try workspace(3).tabs == [])
    }

    /// A tab is called by its name, else its terminal's title, else the folder its
    /// shell is in, as the agent says it, and its machine's name until it said one.
    @Test func aTabIsCalledByItsNameItsTitleItsFolderOrItsMachine() throws {
        #expect(try tab(1).label == "build")
        #expect(try tab(1).name == "build")
        #expect(try tab(2).label == "vim notes.txt")
        #expect(try tab(2).name == nil)
        #expect(try tab(3).label == "/srv/app")

        // A title of blanks is none.
        #expect(try tab(5).label == "/var/log")
        #expect(try tab(4).label == "Attic")
        #expect(try tab(6).label == "deploy")

        // The agent says where the shell is now; the catalog, where it was last seen.
        #expect(try tab(1).directory == "/home/me/work")
        #expect(try tab(7).directory == "/var/log")
        #expect(try tab(4).directory == nil)
    }

    /// A workspace is called by its name, else as its first tab is called, else
    /// "Workspace" and its number; an icon and a colour this app does not know are
    /// none, as on the Mac.
    @Test func aWorkspaceIsCalledByItsNameItsFirstTabOrItsNumber() throws {
        #expect(try workspace(1) == WorkspaceShown(
            label: "Work", name: "Work", icon: "hammer", color: .blue, tabs: [1, 2, 3].map(Listing.tab), signal: .working,
            counts: TabCounts(tabs: 3, [.working: 1, .finished: 1]), runsClaudeCode: true
        ))

        #expect(try workspace(4).label == "deploy")
        #expect(try workspace(4).name == nil)
        #expect(try workspace(4).icon == "swift")
        #expect(try workspace(4).color == nil)
        #expect(try workspace(2).icon == nil)
        #expect(Listing.events.first?.workspaces?.compactMap(\.icon).sorted() == ["hammer", "swift", "tortoise"])
        #expect(try workspace(2).label == "Attic")
        #expect(try workspace(3).label == "Workspace 3")
        #expect(ZuttoEngine.WorkspaceColor.allCases.map(\.rawValue) == ["red", "orange", "yellow", "green", "blue", "purple", "pink", "gray"])
    }

    /// What a dot says, and since when, by the machine's clock: a program's own
    /// record for what it does, and for a tab that needs the person the first of the
    /// records that wait. A state this app does not know is no signal.
    @Test func aTabsSignalIsWhatItsProgramReportsAndSinceWhen() throws {
        #expect(try tab(1).signal == .working)
        #expect(try tab(1).signalSince == Date(timeIntervalSince1970: 1_798_113_600))
        #expect(try tab(2).signal == .finished)
        #expect(try tab(2).signalSince == Date(timeIntervalSince1970: 1_798_113_900))

        // Its program is idle, and two tasks it started wait for the person: since the first did.
        #expect(try tab(5).signal == .needsYou)
        #expect(try tab(5).signalSince == Date(timeIntervalSince1970: 1_798_113_700))

        // An agent that says no time.
        #expect(try tab(6).signal == .failed)
        #expect(try tab(6).signalSince == nil)

        #expect(try tab(7).signal == nil)
        #expect(try tab(3).signal == nil)
        #expect(try tab(3).signalSince == nil)

        #expect(try [1, 2, 3, 5, 6, 7].map { try tab($0).runsClaudeCode } == [true, false, false, true, false, false])
        #expect(TabSignal.allCases == [.idle, .finished, .working, .failed, .needsYou])
        #expect(TabSignal.allCases.filter(\.isNews) == [.finished, .failed, .needsYou])
        #expect(TabSignal.allCases.sorted() == TabSignal.allCases)
    }

    /// Whether a tab's session runs, why it ended, and what closing it would end.
    @Test func aTabSaysWhetherItRunsAndWhatRunsInIt() throws {
        #expect(try tab(1).phase == .running)
        #expect(try tab(1).running == .program("claude"))
        #expect(try tab(2).running == .program("vim"))
        #expect(try tab(3).running == .prompt)

        // The agent did not look, could not tell where the shell is, or says no program's name.
        #expect(try tab(7).running == .unknown)
        #expect(try tab(5).running == .unknown)
        #expect(try tab(6).running == .unknown)

        #expect(try tab(4).phase == .ended(.lost))
        #expect(try tab(4).running == .nothing)
        #expect(try tab(8).phase == .ended(.shellEnded))

        #expect(WorkspaceTab.Ending(.asked) == .asked)
        #expect(WorkspaceTab.Ending(.renewing) == .renewing)
        #expect(WorkspaceTab.Ending(nil) == .unknown)
        #expect(WorkspaceTab.Ending(CatalogEndReason(rawValue: "a later word")) == .unknown)
    }

    /// A tab whose start was asked for and is not answered yet is starting.
    @Test func aTabWhoseStartIsNotAnsweredYetIsStarting() throws {
        var catalog = Listing.catalog

        _ = catalog.ask { .restart(id: $0, session: Listing.id("50", 4)) }

        let shown = try #require(ListShown(catalog, of: Listing.machine, called: Listing.name))

        #expect(shown.tabs[Listing.tab(4)]?.phase == .starting)
        #expect(shown.tabs[Listing.tab(1)]?.phase == .running)
    }

    /// The sums are of what is in a thing, at any depth: the most urgent signal, and
    /// how many tabs show which.
    @Test func theSumsAreOfEverythingInAThing() throws {
        #expect(try workspace(4).signal == .failed)
        #expect(try workspace(4).counts == TabCounts(tabs: 3, [.failed: 1]))
        #expect(try workspace(2).signal == .needsYou)
        #expect(try workspace(2).counts == TabCounts(tabs: 2, [.needsYou: 1]))
        #expect(try workspace(2).runsClaudeCode)
        #expect(try workspace(3).signal == nil)
        #expect(try workspace(3).counts == TabCounts(tabs: 0))

        #expect(try folder(1) == FolderShown(
            name: "Infra", items: [.workspace(Listing.workspace(1)), .folder(Listing.folder(2))], signal: .needsYou,
            counts: TabCounts(tabs: 5, [.working: 1, .finished: 1, .needsYou: 1])
        ))

        #expect(try folder(2).counts == TabCounts(tabs: 2, [.needsYou: 1]))
        #expect(try folder(3).signal == nil)
        #expect(try folder(3).counts == TabCounts(tabs: 0))
        #expect(Self.shown?.counts == TabCounts(tabs: 8, [.working: 1, .finished: 1, .needsYou: 1, .failed: 1]))
    }

    @Test func aCountIsOfTabsAndOfThoseThatShowASignal() {
        let counts = TabCounts(tabs: 5, [.needsYou: 2, .working: 1, .idle: 0])

        #expect(counts.tabs == 5)
        #expect(counts[.needsYou] == 2)
        #expect(counts[.working] == 1)
        #expect(counts[.failed] == 0)
        #expect(counts == TabCounts(tabs: 5, [.working: 1, .needsYou: 2]))
        #expect(counts + TabCounts(tabs: 1, [.needsYou: 1]) == TabCounts(tabs: 6, [.working: 1, .needsYou: 3]))
        #expect(TabCounts(of: [nil, .idle, .needsYou, nil]) == TabCounts(tabs: 4, [.idle: 1, .needsYou: 1]))
    }

    /// A session whose id is no UUID is no tab, as on the Mac, and one in no
    /// workspace is none either.
    @Test func aSessionThatIsNoTabOnTheMacIsNoneHere() throws {
        var catalog = MachineCatalog()

        catalog.mirror = Catalog(
            id: "C",
            workspaces: [CatalogWorkspace(id: "W", number: 1)],
            sessions: [
                CatalogSession(id: "no uuid", socket: "", workspace: "W"),
                CatalogSession(id: Listing.id("50", 1), socket: "", workspace: nil),
                CatalogSession(id: Listing.id("50", 2), socket: "", workspace: "W", name: "  "),
            ]
        )

        let shown = try #require(ListShown(catalog, of: Listing.machine, called: "Attic"))

        #expect(shown.order == [Listing.tab(2)])
        #expect(shown.shownWorkspaces[Workspace.ID(machine: Listing.machine, workspace: "W")]?.tabs == [Listing.tab(2)])

        // A name of blanks is given back as it is, and nothing is called by it.
        #expect(shown.tabs[Listing.tab(2)]?.name == "  ")
        #expect(shown.tabs[Listing.tab(2)]?.label == "Attic")
    }

    /// The icons this app knows are the Mac's, by the file the Mac app's test holds
    /// its own list to.
    @Test func theIconsAreTheMacs() {
        #expect(WorkspaceIcons.names == Listing.icons)
        #expect(Listing.icons.count == 40)
        #expect(WorkspaceIcons.known("hammer") == "hammer")
        #expect(WorkspaceIcons.known("tortoise") == nil)
        #expect(WorkspaceIcons.known(nil) == nil)
    }

    // MARK: Whatever a machine tells

    private static func session(_ number: Int, in workspace: String, state: String = "running", more: String = "") -> String {
        "{\"id\":\"\(Listing.id("50", number))\",\(more)\"socket\":\"\",\"state\":\"\(state)\",\"workspace\":\"\(workspace)\"}"
    }

    private static func snapshot(folders: [String] = [], sessions: [String] = [], statuses: String = "{}", workspaces: [String]) -> String {
        "{\"catalog_id\":\"C1\",\"event\":\"snapshot\",\"folders\":[\(folders.joined(separator: ","))],\"revision\":1,"
            + "\"sessions\":[\(sessions.joined(separator: ","))],\"statuses\":\(statuses),\"workspaces\":[\(workspaces.joined(separator: ","))]}"
    }

    private static func shown(_ snapshot: String) throws -> ListShown {
        try #require(ListShown(Listing.catalog(told: [snapshot]), of: Listing.machine, called: "Attic"))
    }

    /// Only a session that is said to have ended has: a state a later agent may
    /// have is one that runs, as on the Mac.
    @Test func aStateThisAppDoesNotKnowIsNoEndedSession() throws {
        let workspace = Listing.id("A0", 1)

        let shown = try Self.shown(Self.snapshot(
            sessions: [Self.session(1, in: workspace, state: "paused"), Self.session(2, in: workspace, state: "ended")],
            workspaces: ["{\"id\":\"\(workspace)\",\"number\":1}"]
        ))

        #expect(shown.tabs[Listing.tab(1)]?.phase == .running)
        #expect(shown.tabs[Listing.tab(1)]?.running == .unknown)
        #expect(shown.tabs[Listing.tab(2)]?.phase == .ended(.unknown))
        #expect(shown.tabs[Listing.tab(2)]?.running == .nothing)
    }

    /// Of what is told twice under one id the first counts: a list has each
    /// workspace, folder and tab once, and counts it once.
    @Test func whatIsToldTwiceUnderOneIdIsListedOnce() throws {
        let workspace = Listing.id("A0", 1)
        let folder = "{\"id\":\"\(Listing.id("F0", 1))\",\"name\":\"F\"}"

        let shown = try Self.shown(Self.snapshot(
            folders: [folder, folder.replacingOccurrences(of: "\"F\"", with: "\"again\"")],
            sessions: [Self.session(1, in: workspace, more: "\"name\":\"first\","), Self.session(1, in: workspace, more: "\"name\":\"again\",")],
            statuses: "{\"\(Listing.id("50", 1))\":[{\"id\":\"\",\"state\":\"blocked\"}]}",
            workspaces: ["{\"id\":\"\(workspace)\",\"name\":\"first\",\"number\":1}", "{\"id\":\"\(workspace)\",\"name\":\"again\",\"number\":2}"]
        ))

        #expect(Set(shown.items) == [.workspace(Listing.workspace(1)), .folder(Listing.folder(1))])
        #expect(shown.items.count == 2)
        #expect(shown.workspaces == [Listing.workspace(1)])
        #expect(shown.order == [Listing.tab(1)])
        #expect(shown.shownWorkspaces[Listing.workspace(1)]?.tabs == [Listing.tab(1)])
        #expect(shown.shownWorkspaces[Listing.workspace(1)]?.name == "first")
        #expect(shown.tabs[Listing.tab(1)]?.name == "first")
        #expect(shown.folders[Listing.folder(1)]?.name == "F")
        #expect(shown.counts == TabCounts(tabs: 1, [.needsYou: 1]))
    }

    /// A session whose workspace is not there is no tab, and is counted nowhere.
    @Test func aSessionWhoseWorkspaceIsNotThereIsNoTab() throws {
        let workspace = Listing.id("A0", 1)

        let shown = try Self.shown(Self.snapshot(
            sessions: [Self.session(1, in: workspace), Self.session(2, in: Listing.id("A0", 99))],
            statuses: "{\"\(Listing.id("50", 2))\":[{\"id\":\"\",\"state\":\"blocked\"}]}",
            workspaces: ["{\"id\":\"\(workspace)\",\"number\":1}"]
        ))

        #expect(shown.order == [Listing.tab(1)])
        #expect(Array(shown.tabs.keys) == [Listing.tab(1)])
        #expect(shown.counts == TabCounts(tabs: 1))
        #expect(shown.news.isEmpty)
    }

    /// A list has what it reaches from its top, and counts nothing else: a workspace
    /// in a folder that is not there, or in a folder that is in itself or in one
    /// that is in it, is in no list, and neither are its tabs. The shared library
    /// lets no such catalog be: this one is put together as none is told.
    @Test func whatTheListDoesNotReachIsNotInIt() throws {
        let ids = (1...4).map { Listing.id("A0", $0) }
        var catalog = MachineCatalog()
        var mirror = Catalog(id: "C")

        mirror.items = [
            .folder(CatalogFolder(id: Listing.id("F0", 1), name: "in itself", folder: Listing.id("F0", 1))),
            .folder(CatalogFolder(id: Listing.id("F0", 2), name: "in the next", folder: Listing.id("F0", 3))),
            .folder(CatalogFolder(id: Listing.id("F0", 3), name: "in the one before", folder: Listing.id("F0", 2))),
            .workspace(CatalogWorkspace(id: ids[0], number: 1)),
            .workspace(CatalogWorkspace(id: ids[1], number: 2, folder: Listing.id("F0", 9))),
            .workspace(CatalogWorkspace(id: ids[2], number: 3, folder: Listing.id("F0", 1))),
            .workspace(CatalogWorkspace(id: ids[3], number: 4, folder: Listing.id("F0", 3))),
        ]

        mirror.sessions = (1...4).map { CatalogSession(id: Listing.id("50", $0), socket: "", workspace: ids[$0 - 1]) }
        catalog.mirror = mirror
        catalog.statuses = Dictionary(uniqueKeysWithValues: (1...4).map { (Listing.id("50", $0), [CatalogProgramStatus(id: "", state: "blocked")]) })

        let shown = try #require(ListShown(catalog, of: Listing.machine, called: "Attic"))

        #expect(shown.items == [.workspace(Listing.workspace(1))])
        #expect(shown.workspaces == [Listing.workspace(1)])
        #expect(Array(shown.shownWorkspaces.keys) == [Listing.workspace(1)])
        #expect(shown.folders.isEmpty)
        #expect(Array(shown.tabs.keys) == [Listing.tab(1)])
        #expect(shown.order == [Listing.tab(1)])
        #expect(shown.counts == TabCounts(tabs: 1, [.needsYou: 1]))
        #expect(shown.news == [TabNews(tab: Listing.tab(1), signal: .needsYou)])
    }

    /// Folders told twice, each in the one before: every one is in the list once,
    /// however deep, and the list is made in no time. Told so, a list that took
    /// each of them as often as it came was made in a time that doubled with each
    /// level.
    @Test(.timeLimit(.minutes(1))) func foldersToldTwiceInEachOtherAreEachListedOnce() throws {
        let depth = 60
        var folders: [String] = []

        for level in 1...depth {
            let parent = level > 1 ? "\"folder\":\"\(Listing.id("F0", level - 1))\"," : ""
            let one = "{\(parent)\"id\":\"\(Listing.id("F0", level))\",\"name\":\"F\(level)\"}"

            folders += [one, one]
        }

        let workspace = "{\"folder\":\"\(Listing.id("F0", depth))\",\"id\":\"\(Listing.id("A0", 1))\",\"number\":1}"
        let shown = try Self.shown(Self.snapshot(folders: folders, sessions: [Self.session(1, in: Listing.id("A0", 1))], workspaces: [workspace]))

        #expect(shown.items == [.folder(Listing.folder(1))])
        #expect(shown.folders.count == depth)
        #expect(shown.folders[Listing.folder(depth)]?.items == [.workspace(Listing.workspace(1))])
        #expect(shown.folders[Listing.folder(1)]?.counts.tabs == 1)
        #expect(shown.workspaces == [Listing.workspace(1)])
    }

    /// A list has no more of each kind than a catalog takes, and no text longer than
    /// an agent keeps it, without the control characters an agent takes out.
    @Test func aListIsNoLargerThanACatalog() throws {
        let workspace = Listing.id("A0", 1)
        let long = String(repeating: "x", count: 2000)

        let shown = try Self.shown(Self.snapshot(
            folders: (1...200).map { "{\"id\":\"\(Listing.id("F0", $0))\",\"name\":\"\(long)\"}" },
            sessions: (1...300).map { Self.session($0, in: workspace, more: $0 == 1 ? "\"name\":\"\(long)\"," : $0 == 2 ? "\"name\":\"a\\nb\\u0000c\"," : $0 == 3 ? "\"directory\":\"/\(long)\"," : "") },
            workspaces: (1...200).map { "{\"icon\":\"no.such.symbol.\(long)\",\"id\":\"\(Listing.id("A0", $0))\",\"name\":\"\(long)\",\"number\":\($0)}" }
        ))

        #expect(shown.folders.count == CatalogLimits.folders)
        #expect(shown.workspaces.count == CatalogLimits.workspaces)
        #expect(shown.order.count == CatalogLimits.sessions)
        #expect(shown.folders[Listing.folder(1)]?.name.utf8.count == CatalogLimits.textBytes)
        #expect(shown.shownWorkspaces[Listing.workspace(1)]?.icon == nil)
        #expect(shown.shownWorkspaces[Listing.workspace(1)]?.name?.utf8.count == CatalogLimits.textBytes)
        #expect(shown.shownWorkspaces[Listing.workspace(1)]?.label.utf8.count == CatalogLimits.textBytes)
        #expect(shown.tabs[Listing.tab(1)]?.label.utf8.count == CatalogLimits.textBytes)
        #expect(shown.tabs[Listing.tab(2)]?.label == "abc")
        #expect(shown.tabs[Listing.tab(3)]?.directory == nil)
        #expect(shown.tabs[Listing.tab(3)]?.label == "Attic")

        // A title and what a program reports are bounded as an agent bounds them.
        var catalog = Listing.catalog(told: [Self.snapshot(sessions: [Self.session(1, in: workspace)], workspaces: ["{\"id\":\"\(workspace)\",\"number\":1}"])])

        catalog.titles[Listing.id("50", 1)] = long
        // Of more records than an agent keeps, the first go, here the program's own.
        catalog.statuses[Listing.id("50", 1)] = [CatalogProgramStatus(id: "", state: "blocked")] + Self.tasks(CatalogLimits.statusRecords)

        let bounded = try #require(ListShown(catalog, of: Listing.machine, called: "Attic")?.tabs[Listing.tab(1)])

        #expect(bounded.label.utf8.count == CatalogLimits.titleBytes)
        #expect(bounded.signal == nil)
    }

    /// A program with many tasks at work gives its tab its signal, wherever its own
    /// record is among theirs: last, when it was updated last.
    @Test func aProgramWithManyTasksGivesItsSignal() throws {
        let workspace = Listing.id("A0", 1)
        var catalog = Listing.catalog(told: [Self.snapshot(sessions: [Self.session(1, in: workspace)], workspaces: ["{\"id\":\"\(workspace)\",\"number\":1}"])])

        catalog.statuses[Listing.id("50", 1)] = Self.tasks(9) + [CatalogProgramStatus(id: "", state: "blocked")]

        #expect(ListShown(catalog, of: Listing.machine, called: "Attic")?.tabs[Listing.tab(1)]?.signal == .needsYou)
    }

    /// The records of so many tasks at work.
    private static func tasks(_ count: Int) -> [CatalogProgramStatus] {
        (0..<count).map { CatalogProgramStatus(id: "task-\($0)", state: "working") }
    }

    /// Since when a tab shows its signal is said by the record that gives the
    /// signal: the program's own, the first without an id whose state this app knows;
    /// for a tab that needs the person the earliest moment said of what is blocked,
    /// the program or a task. A moment that is none, as one before 1970, is none.
    @Test(arguments: [
        ("the program's own record", #"[{"entered":{"working":5000,"idle":1000},"id":"","state":"working"}]"#, ZuttoEngine.TabSignal.working, 5.0),
        ("the first of two records without an id", #"[{"entered":{"working":5000},"id":"","state":"working"},{"entered":{"idle":1000},"id":"","state":"idle"}]"#, .working, 5.0),
        ("not a record whose state is not known", #"[{"entered":{"napping":1000},"id":"","state":"napping"},{"entered":{"working":5000},"id":"","state":"working"}]"#, .working, 5.0),
        ("not a task's, while the program gives the signal", #"[{"entered":{"done":7000},"id":"","state":"done"},{"entered":{"working":1000},"id":"t","state":"working"}]"#, .finished, 7.0),
        ("a blocked task's", #"[{"entered":{"working":5000},"id":"","state":"working"},{"entered":{"blocked":3000},"id":"t","state":"blocked"}]"#, .needsYou, 3.0),
        ("the earliest of what is blocked", #"[{"entered":{"blocked":4000},"id":"","state":"blocked"},{"entered":{"blocked":3000},"id":"t","state":"blocked"},{"entered":{"blocked":9000},"id":"u","state":"blocked"}]"#, .needsYou, 3.0),
        ("the program's, when a blocked task says no time", #"[{"entered":{"blocked":2000},"id":"","state":"blocked"},{"id":"t","state":"blocked"}]"#, .needsYou, 2.0),
        ("none where the agent said none", #"[{"id":"","state":"working"}]"#, .working, nil),
        ("none for a moment before 1970", #"[{"entered":{"working":-5},"id":"","state":"working"}]"#, .working, nil),
        ("none for the time of another state", #"[{"entered":{"idle":1000},"id":"","state":"working"}]"#, .working, nil),
    ] as [(String, String, ZuttoEngine.TabSignal, Double?)])
    func sinceWhenIsSaidByTheRecordThatGivesTheSignal(what: String, statuses: String, signal: ZuttoEngine.TabSignal, since: Double?) throws {
        let workspace = Listing.id("A0", 1)

        let shown = try Self.shown(Self.snapshot(
            sessions: [Self.session(1, in: workspace)],
            statuses: "{\"\(Listing.id("50", 1))\":\(statuses)}",
            workspaces: ["{\"id\":\"\(workspace)\",\"number\":1}"]
        ))

        #expect(shown.tabs[Listing.tab(1)]?.signal == signal, "\(what)")
        #expect(shown.tabs[Listing.tab(1)]?.signalSince == since.map(Date.init(timeIntervalSince1970:)), "\(what)")
    }

    /// The folder a shell was last said to be in stands in when the agent says none
    /// now, before what the catalog kept.
    @Test func theLastFolderSaidStandsInForNone() throws {
        let workspace = Listing.id("A0", 1)
        let session = Listing.id("50", 1)
        var catalog = Listing.catalog(told: [Self.snapshot(sessions: [Self.session(1, in: workspace, more: "\"directory\":\"/kept\",")], workspaces: ["{\"id\":\"\(workspace)\",\"number\":1}"])])

        func directory(last: String?) -> String? {
            ListShown(catalog, of: Listing.machine, called: "Attic", directories: last.map { [session: $0] } ?? [:])?.tabs[Listing.tab(1)]?.directory
        }

        #expect(directory(last: nil) == "/kept")
        #expect(directory(last: "/last") == "/last")

        catalog.facts[session] = CatalogFacts(atPrompt: true)

        #expect(directory(last: "/last") == "/last")

        catalog.facts[session] = CatalogFacts(directory: "/now", atPrompt: true)

        #expect(directory(last: "/last") == "/now")
    }

    // MARK: Ids

    /// An id names its machine, is a text, and comes back from that text.
    @Test func anIdNamesItsMachineAndIsAText() throws {
        let tab = Listing.tab(1)

        #expect(tab.machine == Listing.machine)
        #expect(tab.rawValue == Listing.machine.rawValue + "/" + Listing.id("50", 1))
        #expect(WorkspaceTab.ID(rawValue: tab.rawValue) == tab)
        #expect(Workspace.ID(rawValue: Listing.workspace(2).rawValue) == Listing.workspace(2))
        #expect(WorkspaceFolder.ID(rawValue: Listing.folder(3).rawValue) == Listing.folder(3))
        #expect(WorkspaceTab.ID(rawValue: "no slash") == nil)
        #expect(Listing.workspace(1).machine == Listing.machine && Listing.folder(1).machine == Listing.machine)

        // The same id on another machine is another id, and ids are the same by their two parts.
        let elsewhere = WorkspaceTab.ID(machine: Bench.machineID(2), session: Listing.id("50", 1))

        #expect(elsewhere != tab)
        #expect(Set([tab, elsewhere, Listing.tab(1), Listing.tab(2)]).count == 3)
        #expect(Listing.tab(1).hashValue == tab.hashValue)
        #expect(Set([Listing.workspace(1), Listing.workspace(1), Listing.workspace(2)]).count == 2)
        #expect(Set([Listing.folder(1), Listing.folder(1), Listing.folder(2)]).count == 2)

        let coded = try JSONEncoder().encode([ListItem.ID.workspace(Listing.workspace(1)), .folder(Listing.folder(1))])

        #expect(try JSONDecoder().decode([ListItem.ID].self, from: coded) == [.workspace(Listing.workspace(1)), .folder(Listing.folder(1))])
        #expect(try JSONDecoder().decode(WorkspaceTab.ID.self, from: try JSONEncoder().encode(tab)) == tab)
    }

    /// Each way a tab's session can have ended has a sentence.
    @Test func eachEndingHasASentence() {
        let sentences = [WorkspaceTab.Ending.shellEnded, .lost, .asked, .renewing, .unknown].map { String(localized: $0.explanation) }

        #expect(sentences == [
            "This tab's shell ended as soon as it started.",
            "This tab's session was lost: its machine restarted, or its process was ended.",
            "This tab's session was ended.",
            "This tab's session was ended to be started again under the newest Zutto there.",
            "This tab's session ended.",
        ])
    }
}
