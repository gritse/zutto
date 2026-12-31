//
//  ChangesReducerTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
import ZuttoSSH

/// What the person changes on a machine, as whole states and every effect: each
/// change is asked through one doorway and shown at once, the requests of one thing
/// the person did fail as one, and what was given up is said only once the
/// machine's list is known again. The machine keeps the catalog of `Listing`:
///
/// ```
/// deploy (4)       6 "deploy" and 7 "logs", a split, and 8 "old", ended
/// Infra/
///   Work (1)       1 "build", 2 "vim notes.txt", 3 "/srv/app"
///   DNS/
///     Attic (2)    4 "Attic", ended, and 5 "/var/log"
/// Empty/
/// Workspace 3 (3)  no tab
/// ```
nonisolated struct ChangesReducerTests {
    private static let one = Listing.machine
    private static let machine = one.catalog

    /// The ids the store would make for what is new.
    private static let newTab = WorkspaceTab.ID(machine: one, session: Listing.id("5E", 1))
    private static let newWorkspace = Workspace.ID(machine: one, workspace: Listing.id("AE", 1))
    private static let newFolder = WorkspaceFolder.ID(machine: one, folder: Listing.id("FE", 1))

    private static func session(_ number: Int) -> String {
        Listing.id("50", number)
    }

    private static func workspace(_ number: Int) -> String {
        Listing.id("A0", number)
    }

    private static func folder(_ number: Int) -> String {
        Listing.id("F0", number)
    }

    /// One machine that is connected, with the app in front: its agent followed
    /// over a link, and its list known.
    private static func ready() -> MobileState {
        var state = MobileState()

        state.push.client.isSilent = true

        var known = Listing.catalog

        known.phase = .ready

        state.machines.records = [.sample(1, name: Listing.name)]
        state.machines.phoneKey = .ready(line: "a line")
        state.machines.installation = "this run"
        state.connections.numbered = 1
        state.connections.records = [one: ConnectionRecord(number: 1, phase: .open)]
        state.presence = .there
        state.zutto = "this run"
        state.catalog = CatalogState(machines: [machine: known], zutto: "this run")

        // Where the agent said its sessions' shells are, as the reducer keeps it
        // when it is told.
        state.directories[one] = known.facts.compactMapValues { $0.directory }

        return state
    }

    private static func known(_ state: MobileState) -> MachineCatalog {
        state.catalog?.machines[machine] ?? MachineCatalog()
    }

    private static func send(_ requests: [CatalogRequest]) -> [MobileEffect] {
        requests.map { .catalog(.send(machine, $0)) }
    }

    /// A failed change of the machine's: the first of its run, unless told otherwise.
    private static func failed(_ what: FailedChange.What, _ label: String?, _ why: FailedChange.Why, id: Int = 1) -> FailedChange {
        FailedChange(id: id, machine: one, what: what, label: label, why: why)
    }

    /// Applies one action and compares the whole state and every effect.
    private func expect(
        _ action: MobileAction,
        on state: inout MobileState,
        effects expected: [MobileEffect] = [],
        sourceLocation: SourceLocation = #_sourceLocation,
        _ change: (inout MobileState) -> Void = { _ in }
    ) {
        var wanted = state

        change(&wanted)

        let effects = mobileReduce(state: &state, action: action)

        #expect(effects == expected, sourceLocation: sourceLocation)
        #expect(state.changes == wanted.changes, sourceLocation: sourceLocation)
        #expect(state.catalog == wanted.catalog, sourceLocation: sourceLocation)
        #expect(state == wanted, sourceLocation: sourceLocation)
    }

    /// Applies a word of the machine's agent: the shared library's part of the state
    /// is what its own reducer makes of it, and the effects are that reducer's,
    /// unless others are named. A word that changes the machine's list has it kept.
    private func expect(
        agent action: CatalogAction,
        on state: inout MobileState,
        effects expected: [MobileEffect]? = nil,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ change: (inout MobileState) -> Void = { _ in }
    ) {
        var catalog = state.catalog ?? CatalogState(zutto: "")
        let made = catalogReduce(catalog: &catalog, action: action)
        let told = catalog.machines[Self.machine]
        var saved: SavedList?

        if told?.mirror?.revision != Self.known(state).mirror?.revision {
            saved = told.flatMap { SavedList($0, directories: state.directories[Self.one] ?? [:]) }
        }

        let saving = saved.map { [MobileEffect.lists(.write(Self.one, $0))] } ?? []

        expect(.catalog(action), on: &state, effects: (expected ?? made.effects.map(MobileEffect.catalog)) + saving, sourceLocation: sourceLocation) {
            $0.catalog = catalog
            $0.savedLists[Self.one] = saved ?? $0.savedLists[Self.one]
            change(&$0)
        }
    }

    /// What the machine's agent tells when it makes requests, as the agent's own
    /// code makes them, on the catalog it told last.
    private static func events(making requests: [CatalogRequest], in state: MobileState) -> [CatalogEvent] {
        var catalog = known(state).mirror ?? Catalog(id: "")

        return requests.flatMap { catalog.apply($0, socketFolder: "/tmp/zutto").events }
    }

    /// The machine's agent is not reached and not tried again, the person has it
    /// tried, and it answers: with these events before its answer to `subscribe`.
    private func loseAndFindTheAgent(of state: inout MobileState, telling events: [CatalogEvent] = [], sourceLocation: SourceLocation = #_sourceLocation) {
        _ = mobileReduce(state: &state, action: .catalog(.unreachable(Self.machine, .notInstalled)))
        _ = mobileReduce(state: &state, action: .catalog(.retry(Self.machine)))
        _ = mobileReduce(state: &state, action: .catalog(.connected(Self.machine, seed: Bench.id(99), build: .tests)))

        for event in events {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        #expect(state.changes.failed == nil, sourceLocation: sourceLocation)
        #expect(Self.known(state).phase != .ready, sourceLocation: sourceLocation)

        let subscription = Self.known(state).subscription ?? 0

        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .done(id: subscription, revision: 0))))

        #expect(Self.known(state).phase == .ready, sourceLocation: sourceLocation)
    }

    // MARK: Asked, and shown at once

    @Test func aNewTabIsAskedAndShownAtOnce() throws {
        var state = Self.ready()
        let request = CatalogRequest.create(id: 1, session: Self.newTab.session, in: Self.workspace(1), directory: "/srv/app")

        expect(.change(.newTab(Self.newTab, in: Listing.workspace(1), directory: "/srv/app")), on: &state, effects: Self.send([request])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: request]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .newTab, label: "Work", open: [1: request])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.shownWorkspaces[Listing.workspace(1)]?.tabs == [1, 2, 3].map(Listing.tab) + [Self.newTab])
        #expect(list.tabs[Self.newTab]?.phase == .starting)
        #expect(state.changes.failed == nil)

        // The agent made it: nothing is awaited any more, and nothing failed.
        for event in Self.events(making: [request], in: state) {
            expect(agent: .told(Self.machine, event), on: &state)
        }

        expect(agent: .replied(Self.machine, .done(id: 1, revision: 8)), on: &state) {
            $0.changes.asked = [:]
        }

        #expect(state.list(of: Self.one)?.tabs[Self.newTab]?.phase == .running)
    }

    @Test func aNewWorkspaceIsAskedWithItsTabAsOneChange() throws {
        var state = Self.ready()

        let requests: [CatalogRequest] = [
            .create(id: 1, CatalogWorkspace(id: Self.newWorkspace.inCatalog, number: 5, folder: Self.folder(1))),
            .create(id: 2, session: Self.newTab.session, in: Self.newWorkspace.inCatalog),
        ]

        expect(
            .change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: Listing.folder(1), directory: nil)),
            on: &state,
            effects: Self.send(requests)
        ) {
            $0.catalog?.machines[Self.machine]?.pending = [1: requests[0], 2: requests[1]]
            $0.catalog?.machines[Self.machine]?.asked = 2
            $0.changes.asked = [
                Self.one: [AskedChange(what: .newWorkspace, label: "Infra", open: [1: requests[0], 2: requests[1]], madeWorkspace: Self.newWorkspace.inCatalog)],
            ]
        }

        // The folder's last, with its tab.
        let list = try #require(state.list(of: Self.one))

        #expect(list.folders[Listing.folder(1)]?.items == [.workspace(Listing.workspace(1)), .folder(Listing.folder(2)), .workspace(Self.newWorkspace)])
        #expect(list.shownWorkspaces[Self.newWorkspace]?.tabs == [Self.newTab])
    }

    @Test func aNameIsAskedCutAndTrimmedAndAnEmptyOneGivesTheAutomaticOneBack() {
        var state = Self.ready()
        let named = CatalogRequest.rename(id: 1, workspace: Self.workspace(1), session: Self.session(2), to: "notes")

        expect(.change(.renameTab(Listing.tab(2), to: "  notes \n")), on: &state, effects: Self.send([named])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: named]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .rename, label: "vim notes.txt", open: [1: named])]]
        }

        #expect(state.list(of: Self.one)?.tabs[Listing.tab(2)]?.label == "notes")

        // The name it has is asked no more, and is no failure.
        expect(.change(.renameTab(Listing.tab(2), to: "notes")), on: &state)

        // An empty name, and one of blanks, takes the name away.
        let unnamed = CatalogRequest.rename(id: 2, workspace: Self.workspace(1), session: Self.session(1), to: nil)

        expect(.change(.renameTab(Listing.tab(1), to: "  ")), on: &state, effects: Self.send([unnamed])) {
            $0.catalog?.machines[Self.machine]?.pending[2] = unnamed
            $0.catalog?.machines[Self.machine]?.asked = 2
            $0.changes.asked[Self.one]?.append(AskedChange(what: .rename, label: "build", open: [2: unnamed]))
        }

        #expect(state.list(of: Self.one)?.tabs[Listing.tab(1)]?.label == "claude")

        let workspace = CatalogRequest.rename(id: 3, workspace: Self.workspace(1), to: "Office")

        expect(.change(.renameWorkspace(Listing.workspace(1), to: "Office")), on: &state, effects: Self.send([workspace])) {
            $0.catalog?.machines[Self.machine]?.pending[3] = workspace
            $0.catalog?.machines[Self.machine]?.asked = 3
            $0.changes.asked[Self.one]?.append(AskedChange(what: .rename, label: "Work", open: [3: workspace]))
        }

        #expect(state.changes.failed == nil)
    }

    @Test func anIconAndAColourAreAskedAndShownAtOnceAndNoneGivesTheirOwnBack() {
        let workspace = Listing.workspace(1)
        var state = Self.readyWithoutALook()

        let icon = CatalogRequest.set(id: 1, workspace: Self.workspace(1), icon: "hammer")
        let color = CatalogRequest.set(id: 2, workspace: Self.workspace(1), color: "purple")
        let noIcon = CatalogRequest.set(id: 3, workspace: Self.workspace(1), clear: [CatalogRequest.iconField])
        let noColor = CatalogRequest.set(id: 4, workspace: Self.workspace(1), clear: [CatalogRequest.colorField])

        let steps: [(ChangeAction, CatalogRequest, String?, ZuttoEngine.WorkspaceColor?)] = [
            (.setIcon(workspace, to: "hammer"), icon, "hammer", nil),
            (.setColor(workspace, to: .purple), color, "hammer", .purple),
            (.setIcon(workspace, to: nil), noIcon, nil, .purple),
            (.setColor(workspace, to: nil), noColor, nil, nil),
        ]

        for (index, (action, request, shownIcon, shownColor)) in steps.enumerated() {
            let id = index + 1

            expect(.change(action), on: &state, effects: Self.send([request])) {
                $0.catalog?.machines[Self.machine]?.pending[id] = request
                $0.catalog?.machines[Self.machine]?.asked = id
                $0.changes.asked[Self.one, default: []].append(AskedChange(what: .look, label: "Work", open: [id: request]))
            }

            #expect(state.list(of: Self.one)?.shownWorkspaces[workspace]?.icon == shownIcon)
            #expect(state.list(of: Self.one)?.shownWorkspaces[workspace]?.color == shownColor)

            // What it has already is asked no more, and is no failure.
            expect(.change(action), on: &state)
        }

        #expect(state.changes.failed == nil)
    }

    /// The machine, with a first workspace that was given neither icon nor colour.
    private static func readyWithoutALook() -> MobileState {
        var plain = ready()
        var catalog = known(plain).mirror ?? Catalog(id: "")

        _ = catalog.apply(
            .set(id: 1, workspace: workspace(1), clear: [CatalogRequest.iconField, CatalogRequest.colorField]),
            socketFolder: ""
        )

        plain.catalog?.machines[machine]?.mirror = catalog

        return plain
    }

    /// An icon that is in no Zutto's list would be shown by none.
    @Test func anIconNoZuttoHasIsNotAsked() {
        var state = Self.ready()

        expect(.change(.setIcon(Listing.workspace(1), to: "no.such.symbol")), on: &state)
    }

    @Test func aNewFolderIsAskedAndIsTheLastOfTheTopLevelAtOnce() throws {
        var state = Self.ready()
        let before = try #require(state.list(of: Self.one)?.items)
        let request = CatalogRequest.create(id: 1, folder: CatalogFolder(id: Self.newFolder.inCatalog, name: "Sites"))

        expect(.change(.newFolder(Self.newFolder, named: "  Sites ")), on: &state, effects: Self.send([request])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: request]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .newFolder, label: "Sites", open: [1: request])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.items == before + [.folder(Self.newFolder)])
        #expect(list.folders[Self.newFolder]?.name == "Sites")
        #expect(list.folders[Self.newFolder]?.items.isEmpty == true)

        for event in Self.events(making: [request], in: state) {
            expect(agent: .told(Self.machine, event), on: &state)
        }

        expect(agent: .replied(Self.machine, .done(id: 1, revision: 8)), on: &state) {
            $0.changes.asked = [:]
        }

        #expect(state.list(of: Self.one)?.folders[Self.newFolder]?.name == "Sites")
    }

    /// A folder has no name of its own to go back to: one of blanks makes none, and
    /// leaves the one there is.
    @Test(arguments: ["", " \n "]) func aFolderNeedsAName(typed: String) {
        var state = Self.ready()

        expect(.change(.newFolder(Self.newFolder, named: typed)), on: &state)
        expect(.change(.renameFolder(Listing.folder(1), to: typed)), on: &state)
    }

    /// A machine that has as many folders as it takes says so: it is asked, and what
    /// it refuses is a failed change.
    @Test func aFolderTheMachineRefusesIsAFailedChange() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newFolder(Self.newFolder, named: "Sites")))
        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .refused(id: 1, "too many folders"))))

        #expect(state.changes.failed == FailedChanges([Self.failed(.newFolder, "Sites", .refused(said: "too many folders"))]))
        #expect(state.list(of: Self.one)?.folders[Self.newFolder] == nil)
    }

    @Test func aFolderIsRenamed() {
        var state = Self.ready()
        let request = CatalogRequest.rename(id: 1, folder: Self.folder(1), to: "Servers")

        expect(.change(.renameFolder(Listing.folder(1), to: " Servers ")), on: &state, effects: Self.send([request])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: request]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .rename, label: "Infra", open: [1: request])]]
        }

        #expect(state.list(of: Self.one)?.folders[Listing.folder(1)]?.name == "Servers")

        expect(.change(.renameFolder(Listing.folder(1), to: "Servers")), on: &state)
    }

    /// Nothing ends by it: what was in the folder takes its place, in its order.
    @Test func aFolderThatIsDeletedLeavesWhatWasInItInItsPlace() throws {
        var state = Self.ready()
        let before = try #require(state.list(of: Self.one))
        let request = CatalogRequest.close(id: 1, folder: Self.folder(1))

        expect(.change(.deleteFolder(Listing.folder(1))), on: &state, effects: Self.send([request])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: request]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .delete, label: "Infra", open: [1: request])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.folders[Listing.folder(1)] == nil)
        #expect(list.items == [
            .workspace(Listing.workspace(4)), .workspace(Listing.workspace(1)), .folder(Listing.folder(2)),
            .folder(Listing.folder(3)), .workspace(Listing.workspace(3)),
        ])
        #expect(list.workspaces == before.workspaces)
        #expect(list.order == before.order)
    }

    @Test func tabsAreMovedWithinTheirWorkspaceAndFromAnother() throws {
        var state = Self.ready()

        // A pane takes its split along: 7 before 6 moves 6 and 7, which stay as they are.
        expect(.change(.moveTabs([Listing.tab(7)], before: Listing.tab(6), in: Listing.workspace(4))), on: &state)

        // Past the split's other pane to the end: both panes, one move each.
        let within: [CatalogRequest] = [
            .move(id: 1, workspace: Self.workspace(4), session: Self.session(6), to: 2),
            .move(id: 2, workspace: Self.workspace(4), session: Self.session(7), to: 2),
        ]

        expect(.change(.moveTabs([Listing.tab(7)], before: nil, in: Listing.workspace(4))), on: &state, effects: Self.send(within)) {
            $0.catalog?.machines[Self.machine]?.pending = [1: within[0], 2: within[1]]
            $0.catalog?.machines[Self.machine]?.asked = 2
            $0.changes.asked = [Self.one: [AskedChange(what: .move, label: "logs", open: [1: within[0], 2: within[1]])]]
        }

        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(4)]?.tabs == [8, 6, 7].map(Listing.tab))

        // From another workspace, before a later pane of the split: before the split.
        let across = CatalogRequest.move(id: 3, workspace: Self.workspace(4), session: Self.session(3), to: 1)

        expect(.change(.moveTabs([Listing.tab(3)], before: Listing.tab(7), in: Listing.workspace(4))), on: &state, effects: Self.send([across])) {
            $0.catalog?.machines[Self.machine]?.pending[3] = across
            $0.catalog?.machines[Self.machine]?.asked = 3
            $0.changes.asked[Self.one]?.append(AskedChange(what: .move, label: "/srv/app", open: [3: across]))
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.shownWorkspaces[Listing.workspace(4)]?.tabs == [8, 3, 6, 7].map(Listing.tab))
        #expect(list.shownWorkspaces[Listing.workspace(1)]?.tabs == [1, 2].map(Listing.tab))
        #expect(list.tabs[Listing.tab(3)]?.workspace == Listing.workspace(4))
        #expect(state.changes.failed == nil)
    }

    @Test func workspacesAndFoldersAreMovedToAPlaceOfTheList() throws {
        var state = Self.ready()

        // Work out of its folder, before the folder Empty at the top level.
        let move = CatalogRequest.move(id: 1, workspace: Self.workspace(1), into: nil, to: 2)

        expect(
            .change(.moveItems([.workspace(Listing.workspace(1))], before: .folder(Listing.folder(3)), in: .topLevel(of: Self.one))),
            on: &state,
            effects: Self.send([move])
        ) {
            $0.catalog?.machines[Self.machine]?.pending = [1: move]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .move, label: "Work", open: [1: move])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.items == [
            .workspace(Listing.workspace(4)), .folder(Listing.folder(1)), .workspace(Listing.workspace(1)), .folder(Listing.folder(3)), .workspace(Listing.workspace(3)),
        ])
        #expect(list.folders[Listing.folder(1)]?.items == [.folder(Listing.folder(2))])

        // Where it stands already, nothing is asked, and nothing failed.
        expect(.change(.moveItems([.workspace(Listing.workspace(1))], before: .folder(Listing.folder(3)), in: .topLevel(of: Self.one))), on: &state)
    }

    // MARK: Closing

    /// As on the Mac: a shell at its prompt has nothing to lose.
    @Test(arguments: [
        ([], false),
        ([.nothing], false),
        ([.prompt], false),
        ([.prompt, .nothing, .prompt], false),
        ([.program("make")], true),
        ([.prompt, .program("claude")], true),
        ([.prompt, .unknown], true),
    ] as [([WorkspaceTab.Running], Bool)])
    func closingAsksOnlyWhereAProgramRunsOrNobodyKnows(running: [WorkspaceTab.Running], asks: Bool) {
        let tabs = running.enumerated().map { ClosingQuestion.Entry(id: Listing.tab($0.offset + 1), label: "zsh", running: $0.element) }

        #expect(ClosingQuestion(tabs: tabs, workspace: nil).needsAsking == asks)
    }

    @Test func theQuestionSaysWhatClosingEnds() {
        let state = Self.ready()

        #expect(state.closingQuestion(for: Listing.tab(1)) == ClosingQuestion(
            tabs: [ClosingQuestion.Entry(id: Listing.tab(1), label: "build", running: .program("claude"))],
            workspace: nil
        ))

        let attic = ClosingQuestion.WorkspaceEntry(id: Listing.workspace(2), label: "Attic")

        let whole = ClosingQuestion(
            tabs: [
                ClosingQuestion.Entry(id: Listing.tab(4), label: "Attic", running: .nothing),
                ClosingQuestion.Entry(id: Listing.tab(5), label: "/var/log", running: .unknown),
            ],
            workspace: attic
        )

        #expect(state.closingQuestion(for: Listing.workspace(2)) == whole)
        #expect(whole.needsAsking)

        // A tab that ended, and a workspace without tabs, close without a question.
        #expect(state.closingQuestion(for: Listing.tab(8))?.needsAsking == false)
        #expect(state.closingQuestion(for: Listing.workspace(3)) == ClosingQuestion(
            tabs: [],
            workspace: ClosingQuestion.WorkspaceEntry(id: Listing.workspace(3), label: "Workspace 3")
        ))
        #expect(state.closingQuestion(for: Listing.workspace(3))?.needsAsking == false)

        // What is gone has no question.
        #expect(state.closingQuestion(for: Listing.tab(99)) == nil)
        #expect(state.closingQuestion(for: Listing.workspace(99)) == nil)
        #expect(state.closingQuestion(for: WorkspaceTab.ID(machine: Bench.machineID(2), session: Self.session(1))) == nil)
    }

    /// The last tab of a workspace: the question says that the workspace goes too,
    /// and closing asks for the tab, then for the workspace only if it is empty.
    @Test func theLastTabTakesItsWorkspaceAlong() throws {
        var state = Self.ready()
        let gone = try #require(Self.known(state).mirror?.session(Self.session(4)))

        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .session(CatalogEvent.sessionClosedWord, gone, revision: 8))))

        let question = try #require(state.closingQuestion(for: Listing.tab(5)))

        #expect(question == ClosingQuestion(
            tabs: [ClosingQuestion.Entry(id: Listing.tab(5), label: "/var/log", running: .unknown)],
            workspace: ClosingQuestion.WorkspaceEntry(id: Listing.workspace(2), label: "/var/log")
        ))

        let requests: [CatalogRequest] = [
            .close(id: 1, workspace: Self.workspace(2), session: Self.session(5)),
            .close(id: 2, workspace: Self.workspace(2), onlyIfEmpty: true),
        ]

        expect(.change(.close(question)), on: &state, effects: Self.send(requests)) {
            $0.catalog?.machines[Self.machine]?.pending = [1: requests[0], 2: requests[1]]
            $0.catalog?.machines[Self.machine]?.asked = 2
            $0.changes.asked = [Self.one: [AskedChange(what: .close, label: "/var/log", open: [1: requests[0], 2: requests[1]])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.tabs[Listing.tab(5)] == nil)
        #expect(list.shownWorkspaces[Listing.workspace(2)] == nil)
        #expect(list.folders[Listing.folder(2)]?.items == [])
    }

    /// A workspace is closed tab by tab, each tab the person was shown, and then
    /// only if it is empty: a tab another Zutto opened there after the question
    /// survives, and the workspace with it.
    @Test func aWorkspaceIsClosedTabByTabAndOnlyIfItIsEmpty() throws {
        var state = Self.ready()
        let question = try #require(state.closingQuestion(for: Listing.workspace(2)))

        // Another Zutto opens a tab there while the question stands.
        let other = CatalogRequest.create(id: 40, session: Self.session(9), in: Self.workspace(2))

        for event in Self.events(making: [other], in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(2)]?.tabs == [4, 5, 9].map(Listing.tab))

        let requests: [CatalogRequest] = [
            .close(id: 1, workspace: Self.workspace(2), session: Self.session(4)),
            .close(id: 2, workspace: Self.workspace(2), session: Self.session(5)),
            .close(id: 3, workspace: Self.workspace(2), onlyIfEmpty: true),
        ]

        expect(.change(.close(question)), on: &state, effects: Self.send(requests)) {
            $0.catalog?.machines[Self.machine]?.pending = [1: requests[0], 2: requests[1], 3: requests[2]]
            $0.catalog?.machines[Self.machine]?.asked = 3
            $0.changes.asked = [
                Self.one: [AskedChange(what: .close, label: "Attic", open: [1: requests[0], 2: requests[1], 3: requests[2]])],
            ]
        }

        // Shown at once: the two tabs are gone, the other Zutto's tab and the workspace stay.
        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(2)]?.tabs == [Listing.tab(9)])

        // The agent makes of it what the same requests make of its catalog, and
        // answers each as done: nothing failed.
        for event in Self.events(making: requests, in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        for request in requests {
            _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .done(id: request.id, revision: 11))))
        }

        #expect(state.changes == ChangesState())
        #expect(Self.known(state).pending.isEmpty)
        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(2)]?.tabs == [Listing.tab(9)])
    }

    /// A tab another Zutto moved to another workspace while the question about its
    /// workspace stood is not closed: it runs on where it is, and the workspace that
    /// was asked about closes without it.
    @Test func aTabMovedAwayWhileTheQuestionStoodIsNotClosed() throws {
        var state = Self.ready()
        let question = try #require(state.closingQuestion(for: Listing.workspace(2)))
        let move = CatalogRequest.move(id: 40, workspace: Self.workspace(3), session: Self.session(5), to: 0)

        for event in Self.events(making: [move], in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        #expect(state.list(of: Self.one)?.tabs[Listing.tab(5)]?.workspace == Listing.workspace(3))

        let requests: [CatalogRequest] = [
            .close(id: 1, workspace: Self.workspace(2), session: Self.session(4)),
            .close(id: 2, workspace: Self.workspace(2), onlyIfEmpty: true),
        ]

        expect(.change(.close(question)), on: &state, effects: Self.send(requests)) {
            $0.catalog?.machines[Self.machine]?.pending = [1: requests[0], 2: requests[1]]
            $0.catalog?.machines[Self.machine]?.asked = 2
            $0.changes.asked = [Self.one: [AskedChange(what: .close, label: "Attic", open: [1: requests[0], 2: requests[1]])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.shownWorkspaces[Listing.workspace(2)] == nil)
        #expect(list.shownWorkspaces[Listing.workspace(3)]?.tabs == [Listing.tab(5)])

        // A question about the tab alone closes it wherever it is.
        var other = Self.ready()
        let single = try #require(other.closingQuestion(for: Listing.tab(2)))
        let away = CatalogRequest.move(id: 40, workspace: Self.workspace(3), session: Self.session(2), to: 0)

        for event in Self.events(making: [away], in: other) {
            _ = mobileReduce(state: &other, action: .catalog(.told(Self.machine, event)))
        }

        let close = CatalogRequest.close(id: 1, workspace: Self.workspace(3), session: Self.session(2))

        expect(.change(.close(single)), on: &other, effects: Self.send([close])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: close]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .close, label: "vim notes.txt", open: [1: close])]]
        }
    }

    /// A tab of the question that is gone by now is closed already: nothing is
    /// asked for it, and a question of which everything is gone asks nothing.
    @Test func whatIsGoneIsClosedAlready() throws {
        var state = Self.ready()
        let question = try #require(state.closingQuestion(for: Listing.workspace(2)))
        let both = [4, 5].compactMap { Self.known(state).mirror?.session(Self.session($0)) }
        let workspace = try #require(Self.known(state).mirror?.workspace(Self.workspace(2)))

        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .session(CatalogEvent.sessionClosedWord, both[0], revision: 8))))

        var one = state

        let requests: [CatalogRequest] = [
            .close(id: 1, workspace: Self.workspace(2), session: Self.session(5)),
            .close(id: 2, workspace: Self.workspace(2), onlyIfEmpty: true),
        ]

        expect(.change(.close(question)), on: &one, effects: Self.send(requests)) {
            $0.catalog?.machines[Self.machine]?.pending = [1: requests[0], 2: requests[1]]
            $0.catalog?.machines[Self.machine]?.asked = 2
            $0.changes.asked = [Self.one: [AskedChange(what: .close, label: "Attic", open: [1: requests[0], 2: requests[1]])]]
        }

        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .session(CatalogEvent.sessionClosedWord, both[1], revision: 9))))
        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .workspace(CatalogEvent.workspaceClosedWord, workspace, revision: 10))))

        expect(.change(.close(question)), on: &state)
    }

    // MARK: Start Again

    @Test func anEndedTabIsStartedAgainTheWayEveryChangeIsAsked() {
        var state = Self.ready()
        let request = CatalogRequest.restart(id: 1, session: Self.session(4))

        expect(.tab(.startAgain(Listing.tab(4))), on: &state, effects: Self.send([request])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: request]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .startAgain, label: "Attic", open: [1: request])]]
        }

        #expect(state.list(of: Self.one)?.tabs[Listing.tab(4)]?.phase == .starting)

        // A second tap while the answer is awaited asks nothing, and a tab that
        // runs has nothing to start: neither is a failure.
        expect(.tab(.startAgain(Listing.tab(4))), on: &state)
        expect(.tab(.startAgain(Listing.tab(1))), on: &state)

        // The agent refuses: the tab is ended again, and the change failed.
        expect(agent: .replied(Self.machine, .notApplicable(id: 1, "no session \(Self.session(4))")), on: &state) {
            $0.changes.asked = [:]
            $0.changes.show(Self.failed(.startAgain, "Attic", .refused(said: "no session \(Self.session(4))")))
        }

        #expect(state.list(of: Self.one)?.tabs[Listing.tab(4)]?.phase == .ended(.lost))
    }

    // MARK: A machine that takes no changes

    /// What keeps a machine from taking changes.
    enum NotTaking: String, Sendable, CaseIterable, CustomTestStringConvertible {
        case away, connecting, reconnecting, unreachable, left, linkGone, linkUnproven

        var testDescription: String {
            rawValue
        }

        func apply(to state: inout MobileState) {
            let machine = Listing.machine

            switch self {
            case .away: state.presence = .away
            case .connecting: state.catalog?.machines[machine.catalog]?.phase = .connecting
            case .reconnecting: state.catalog?.machines[machine.catalog]?.phase = .reconnecting(.noReply)
            case .unreachable: state.catalog?.machines[machine.catalog]?.phase = .unreachable(.notInstalled)
            case .linkGone: state.connections.records[machine]?.phase = .idle
            case .linkUnproven: state.connections.records[machine]?.phase = .unproven

            case .left:
                state.catalog?.machines[machine.catalog]?.phase = .connecting
                state.catalog?.machines[machine.catalog]?.isLeft = true
            }
        }
    }

    /// Each thing the person can do, with what it is about.
    private static var everyChange: [(action: MobileAction, what: FailedChange.What, label: String?)] {
        let question = ClosingQuestion(
            tabs: [ClosingQuestion.Entry(id: Listing.tab(1), label: "build", running: .unknown)],
            workspace: nil
        )

        return [
            (.change(.newTab(newTab, in: Listing.workspace(1), directory: nil)), .newTab, "Work"),
            (.change(.newWorkspace(newWorkspace, tab: newTab, in: nil, directory: nil)), .newWorkspace, nil),
            (.change(.newWorkspace(newWorkspace, tab: newTab, in: Listing.folder(1), directory: nil)), .newWorkspace, "Infra"),
            (.change(.renameTab(Listing.tab(1), to: "x")), .rename, "build"),
            (.change(.renameWorkspace(Listing.workspace(1), to: "x")), .rename, "Work"),
            (.change(.setIcon(Listing.workspace(1), to: "star")), .look, "Work"),
            (.change(.setColor(Listing.workspace(1), to: .green)), .look, "Work"),
            (.change(.newFolder(newFolder, named: "Sites")), .newFolder, "Sites"),
            (.change(.renameFolder(Listing.folder(1), to: "x")), .rename, "Infra"),
            (.change(.deleteFolder(Listing.folder(1))), .delete, "Infra"),
            (.change(.moveTabs([Listing.tab(1)], before: nil, in: Listing.workspace(1))), .move, "build"),
            (.change(.moveItems([.workspace(Listing.workspace(1))], before: nil, in: .topLevel(of: one))), .move, "Work"),
            (.change(.close(question)), .close, "build"),
            (.tab(.startAgain(Listing.tab(4))), .startAgain, "Attic"),
        ]
    }

    /// Nothing is asked of a machine that takes no changes, whatever the person
    /// does: no request is made, nothing is shown, and the change failed as one that
    /// was never sent.
    @Test(arguments: NotTaking.allCases)
    func nothingIsAskedOfAMachineThatTakesNoChanges(why: NotTaking) {
        for change in Self.everyChange {
            var state = Self.ready()

            why.apply(to: &state)

            #expect(!state.takesChanges(Self.one))

            expect(change.action, on: &state) {
                $0.changes.show(Self.failed(change.what, change.label, .notConnected))
            }
        }
    }

    @Test func aMachineThatIsConnectedTakesChanges() {
        var state = Self.ready()

        #expect(state.takesChanges(Self.one))
        #expect(!state.takesChanges(Bench.machineID(2)))
        #expect(state.facts(of: Listing.tab(1)).canBeAsked)

        // A link in doubt is a link: the machine is asked, and what was asked waits.
        state.connections.records[Self.one]?.phase = .doubted

        #expect(state.takesChanges(Self.one))

        state.catalog = nil

        #expect(!state.takesChanges(Self.one))
    }

    // MARK: What is gone, and what is another machine's

    /// What a change is about is gone, or the place it was to go to is: each is said
    /// as that. A move that names both is about what is gone.
    @Test func whatIsGoneIsNoRequestAndAFailedChange() {
        let gone = Listing.tab(99)
        let nowhere = Listing.workspace(99)

        let changes: [(MobileAction, FailedChange.What, String?, FailedChange.Why)] = [
            (.change(.newTab(Self.newTab, in: nowhere, directory: nil)), .newTab, nil, .placeGone),
            (.change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: Listing.folder(99), directory: nil)), .newWorkspace, nil, .placeGone),
            (.change(.renameTab(gone, to: "x")), .rename, nil, .gone),
            (.change(.renameWorkspace(nowhere, to: "x")), .rename, nil, .gone),
            (.change(.setIcon(nowhere, to: "star")), .look, nil, .gone),
            (.change(.setColor(nowhere, to: nil)), .look, nil, .gone),
            (.change(.renameFolder(Listing.folder(99), to: "x")), .rename, nil, .gone),
            (.change(.deleteFolder(Listing.folder(99))), .delete, nil, .gone),
            (.change(.moveTabs([gone], before: nil, in: Listing.workspace(1))), .move, nil, .gone),
            (.change(.moveTabs([gone], before: nil, in: nowhere)), .move, nil, .gone),
            (.change(.moveTabs([Listing.tab(1)], before: gone, in: Listing.workspace(1))), .move, "build", .placeGone),
            (.change(.moveTabs([Listing.tab(1)], before: Listing.tab(6), in: Listing.workspace(1))), .move, "build", .placeGone),
            (.change(.moveTabs([Listing.tab(1)], before: nil, in: nowhere)), .move, "build", .placeGone),
            (.change(.moveItems([.workspace(nowhere)], before: nil, in: .topLevel(of: Self.one))), .move, nil, .gone),
            (.change(.moveItems([.workspace(nowhere)], before: nil, in: .folder(Listing.folder(99)))), .move, nil, .gone),
            (.change(.moveItems([.workspace(Listing.workspace(1))], before: nil, in: .folder(Listing.folder(99)))), .move, "Work", .placeGone),
            (.change(.moveItems([.workspace(Listing.workspace(4))], before: .workspace(Listing.workspace(1)), in: .topLevel(of: Self.one))), .move, "deploy", .placeGone),
            (.tab(.startAgain(gone)), .startAgain, nil, .gone),
        ]

        for (action, what, label, why) in changes {
            var state = Self.ready()

            expect(action, on: &state) {
                $0.changes.show(Self.failed(what, label, why))
            }
        }
    }

    @Test func nothingMovesFromOneMachineToAnother() {
        let other = Bench.machineID(2)
        let theirTab = WorkspaceTab.ID(machine: other, session: Self.session(1))
        let theirWorkspace = Workspace.ID(machine: other, workspace: Self.workspace(1))

        let changes: [(MobileAction, String?)] = [
            (.change(.moveTabs([theirTab], before: nil, in: Listing.workspace(1))), nil),
            (.change(.moveTabs([Listing.tab(1)], before: theirTab, in: Listing.workspace(1))), "build"),
            (.change(.moveItems([.workspace(theirWorkspace)], before: nil, in: .folder(Listing.folder(1)))), nil),
            (.change(.moveItems([.workspace(Listing.workspace(1))], before: .workspace(theirWorkspace), in: .folder(Listing.folder(1)))), "Work"),
        ]

        for (action, label) in changes {
            var state = Self.ready()

            expect(action, on: &state) {
                $0.changes.show(Self.failed(.move, label, .otherMachine))
            }
        }

        // A new workspace in another machine's folder is none either.
        var state = Self.ready()

        expect(.change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: WorkspaceFolder.ID(machine: other, folder: Self.folder(1)), directory: nil)), on: &state) {
            $0.changes.show(Self.failed(.newWorkspace, nil, .otherMachine))
        }
    }

    /// One drag is one change: a move that names something of another machine, or
    /// something that is gone, fails whole and once, and moves nothing.
    @Test func aMoveThatNamesWhatCannotMoveFailsWholeAndOnce() {
        let theirTab = WorkspaceTab.ID(machine: Bench.machineID(2), session: Self.session(1))
        let theirWorkspace = Workspace.ID(machine: Bench.machineID(2), workspace: Self.workspace(1))

        let moves: [(MobileAction, FailedChange.Why)] = [
            (.change(.moveTabs([Listing.tab(1), theirTab, Listing.tab(99)], before: nil, in: Listing.workspace(1))), .otherMachine),
            (.change(.moveTabs([Listing.tab(1), Listing.tab(99)], before: nil, in: Listing.workspace(1))), .gone),
            (.change(.moveItems([.workspace(Listing.workspace(1)), .workspace(theirWorkspace), .folder(Listing.folder(99))], before: nil, in: .topLevel(of: Self.one))), .otherMachine),
            (.change(.moveItems([.workspace(Listing.workspace(1)), .folder(Listing.folder(99))], before: nil, in: .topLevel(of: Self.one))), .gone),
        ]

        for (action, why) in moves {
            var state = Self.ready()

            expect(action, on: &state) {
                $0.changes.show(Self.failed(.move, nil, why))
            }
        }
    }

    /// The place says whose list is meant: a workspace dropped at the end of
    /// another machine's top level goes nowhere, and to no end of its own.
    @Test func aWorkspaceIsNotMovedToAnotherMachinesTopLevel() {
        var state = Self.ready()
        let other = Bench.machineID(2)

        expect(.change(.moveItems([.workspace(Listing.workspace(1))], before: nil, in: .topLevel(of: other))), on: &state) {
            $0.changes.show(FailedChange(id: 1, machine: other, what: .move, label: "Work", why: .otherMachine))
        }
    }

    /// A folder into itself, or into a folder inside it, is asked of no machine, and
    /// has a reason of its own.
    @Test func aFolderIsNotMovedIntoItself() {
        for target in [Listing.folder(1), Listing.folder(2)] {
            var state = Self.ready()

            expect(.change(.moveItems([.folder(Listing.folder(1))], before: nil, in: .folder(target))), on: &state) {
                $0.changes.show(Self.failed(.move, "Infra", .intoItself))
            }
        }

        // Into another folder it goes.
        var state = Self.ready()
        let effects = mobileReduce(state: &state, action: .change(.moveItems([.folder(Listing.folder(2))], before: nil, in: .folder(Listing.folder(3)))))

        #expect(effects.count == 1)
        #expect(state.changes.failed == nil)
        #expect(state.list(of: Self.one)?.folders[Listing.folder(3)]?.items == [.folder(Listing.folder(2))])
    }

    // MARK: Refused

    @Test func aChangeTheAgentRefusesFailsWithItsWordsAndGoesFromTheList() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newTab(Self.newTab, in: Listing.workspace(1), directory: nil)))

        #expect(state.list(of: Self.one)?.tabs[Self.newTab] != nil)
        #expect(state.facts(of: Self.newTab).isListed)

        expect(agent: .replied(Self.machine, .notApplicable(id: 1, "a catalog has at most 256 sessions")), on: &state) {
            $0.changes.asked = [:]
            $0.changes.show(Self.failed(.newTab, "Work", .refused(said: "a catalog has at most 256 sessions")))
        }

        // The library subscribes from 0, and the tab is gone: its terminal's cover says so.
        #expect(Self.known(state).subscription == 2)
        #expect(state.list(of: Self.one)?.tabs[Self.newTab] == nil)
        #expect(state.facts(of: Self.newTab).isGone)
        #expect(TerminalShown(of: Self.newTab, in: state).cover == .gone)
    }

    /// Another Zutto closes a tab a moment before the agent comes to what the phone
    /// asked of it: the agent tells the closing first, and then refuses. The change
    /// failed as one about what is gone, not with the agent's words for it.
    @Test func whatTheAgentRefusesBecauseItWentMeanwhileIsGone() throws {
        var state = Self.ready()
        let closed = try #require(Self.known(state).mirror?.session(Self.session(1)))

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(1), to: "late")))
        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .session(CatalogEvent.sessionClosedWord, closed, revision: 8))))

        #expect(state.changes.failed == nil)

        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .notApplicable(id: 1, "no session \(Self.session(1))"))))

        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.rename, "build", .gone)]))

        // A new tab whose workspace went failed for the place it was to go to.
        var other = Self.ready()
        let workspace = try #require(Self.known(other).mirror?.workspace(Self.workspace(3)))

        _ = mobileReduce(state: &other, action: .change(.newTab(Self.newTab, in: Listing.workspace(3), directory: nil)))
        _ = mobileReduce(state: &other, action: .catalog(.told(Self.machine, .workspace(CatalogEvent.workspaceClosedWord, workspace, revision: 8))))
        _ = mobileReduce(state: &other, action: .catalog(.replied(Self.machine, .notApplicable(id: 1, "no workspace \(Self.workspace(3))"))))

        #expect(other.changes.failed == FailedChanges([Self.failed(.newTab, "Workspace 3", .placeGone)]))

        // So did a tab moved into a workspace that went, and one moved while it went
        // itself is gone.
        for (closes, why) in [(CatalogEvent.workspace(CatalogEvent.workspaceClosedWord, workspace, revision: 8), FailedChange.Why.placeGone),
                              (.session(CatalogEvent.sessionClosedWord, closed, revision: 8), .gone)] {
            var moved = Self.ready()

            _ = mobileReduce(state: &moved, action: .change(.moveTabs([Listing.tab(1)], before: nil, in: Listing.workspace(3))))
            _ = mobileReduce(state: &moved, action: .catalog(.told(Self.machine, closes)))

            for id in Self.known(moved).pending.keys.sorted() {
                _ = mobileReduce(state: &moved, action: .catalog(.replied(Self.machine, .notApplicable(id: id, "no such thing"))))
            }

            #expect(moved.changes.failed == FailedChanges([Self.failed(.move, "build", why)]), "\(why)")
        }

        // What the agent refuses for another reason keeps its words.
        var third = Self.ready()

        _ = mobileReduce(state: &third, action: .change(.newTab(Self.newTab, in: Listing.workspace(3), directory: nil)))
        _ = mobileReduce(state: &third, action: .catalog(.replied(Self.machine, .notApplicable(id: 1, "a catalog has at most 256 sessions"))))

        #expect(third.changes.failed == FailedChanges([Self.failed(.newTab, "Workspace 3", .refused(said: "a catalog has at most 256 sessions"))]))
    }

    /// The agent's words are another machine's text: one line of it, cleaned and
    /// cut, and "status N" where it gave none.
    @Test func whatAnAgentRefusesWithIsCleaned() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(1), to: "a")))
        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .refused(id: 1, "first line\nno \u{1B}[31mcolours\u{07}  "))))

        #expect(state.changes.failed?.changes == [Self.failed(.rename, "build", .refused(said: "no [31mcolours"))])

        state.changes.failed = nil

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(2), to: "b")))

        let asked = Self.known(state).asked

        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, CatalogReply(id: asked, status: 70))))

        #expect(state.changes.failed?.changes == [Self.failed(.rename, "vim notes.txt", .refused(said: "status 70"), id: 2)])
    }

    /// One tap that is several requests fails as one change, with the first reason:
    /// the 129th workspace, whose tab is then refused for want of it.
    @Test func severalRequestsOfOneTapFailAsOneWithTheFirstReason() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: nil, directory: nil)))

        let tab = Self.known(state).pending[2]

        // The first refusal settles nothing yet: the tab's answer is awaited.
        expect(agent: .replied(Self.machine, .notApplicable(id: 1, "a catalog has at most 128 workspaces")), on: &state) {
            $0.changes.asked[Self.one]?[0].open = tab.map { [2: $0] } ?? [:]
            $0.changes.asked[Self.one]?[0].why = .refused(said: "a catalog has at most 128 workspaces")
        }

        #expect(state.changes.failed == nil)

        // The second one does: one change failed, and no workspace is left to close.
        expect(agent: .replied(Self.machine, .notApplicable(id: 2, "no workspace \(Self.newWorkspace.inCatalog)")), on: &state) {
            $0.changes.asked = [:]
            $0.changes.show(Self.failed(.newWorkspace, nil, .refused(said: "a catalog has at most 128 workspaces")))
        }

        #expect(Self.known(state).pending.isEmpty)
    }

    /// A new workspace whose tab is refused, as the 257th session, was made by
    /// then: it is closed again, only if it is empty, so that none is left behind.
    @Test func aNewWorkspaceWhoseTabIsRefusedIsClosedAgain() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: nil, directory: nil)))

        let made = [Self.known(state).pending[1]].compactMap { $0 }

        for event in Self.events(making: made, in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .done(id: 1, revision: 8))))

        #expect(state.changes.failed == nil)

        // The refusal has the library subscribe from 0, with the next number, and
        // the engine ask for the workspace to be closed, with the one after.
        let subscribe = CatalogRequest.subscribe(id: 3, since: 0)
        let close = CatalogRequest.close(id: 4, workspace: Self.newWorkspace.inCatalog, onlyIfEmpty: true)
        let effects = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .notApplicable(id: 2, "a catalog has at most 256 sessions"))))

        #expect(effects == Self.send([subscribe, close]))
        #expect(Self.known(state).pending == [4: close])
        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.newWorkspace, nil, .refused(said: "a catalog has at most 256 sessions"))]))
        #expect(state.list(of: Self.one)?.shownWorkspaces[Self.newWorkspace] == nil)
    }

    // MARK: No answer

    /// The connection goes before the answer: what was asked is shown on and asked
    /// again with the same number, for about two minutes of tries, and given up
    /// then. Nothing is said, as nothing is known.
    @Test func whatWasAskedIsKeptThroughTwoMinutesOfTriesAndThenGivenUp() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(1), to: "kept")))

        let request = CatalogRequest.rename(id: 1, workspace: Self.workspace(1), session: Self.session(1), to: "kept")
        var waits: [Duration] = []

        while Self.known(state).pending[1] != nil, waits.count < 20 {
            let effects = mobileReduce(state: &state, action: .catalog(.unreachable(Self.machine, .noReply)))

            for case .catalog(.retryLater(_, let wait)) in effects {
                waits.append(wait)
            }

            if Self.known(state).pending[1] != nil {
                #expect(state.changes.asked[Self.one] == [AskedChange(what: .rename, label: "build", open: [1: request])])
                #expect(state.list(of: Self.one)?.tabs[Listing.tab(1)]?.label == "kept")
            }
        }

        #expect(waits.last == .seconds(120))
        #expect(waits.dropLast().reduce(.zero, +) < .seconds(128))
        #expect(waits.dropLast().reduce(.zero, +) > .seconds(100))

        // Given up: the list is back to what the machine told, and nothing is said.
        #expect(state.changes.asked[Self.one] == [AskedChange(what: .rename, label: "build", open: [:], givenUp: [request])])
        #expect(state.changes.failed == nil)
        #expect(state.list(of: Self.one)?.tabs[Listing.tab(1)]?.label == "build")
    }

    /// Given up, and its machine's list known again without it: it failed, with no
    /// answer. Said only then.
    @Test func whatWasGivenUpFailsOnceTheListIsKnownAgainWithoutIt() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newTab(Self.newTab, in: Listing.workspace(1), directory: nil)))

        loseAndFindTheAgent(of: &state)

        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.newTab, "Work", .noAnswer)]))
        #expect(state.list(of: Self.one)?.tabs[Self.newTab] == nil)
    }

    /// Given up, and made after all: the agent had taken it before the connection
    /// went. Nothing is said at all.
    @Test func whatWasGivenUpAndMadeAfterAllIsNoFailure() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newTab(Self.newTab, in: Listing.workspace(1), directory: nil)))

        let made = Self.events(making: Array(Self.known(state).pending.values), in: state)

        loseAndFindTheAgent(of: &state, telling: made)

        #expect(state.changes == ChangesState())
        #expect(state.list(of: Self.one)?.tabs[Self.newTab]?.phase == .running)
    }

    /// A workspace closed and the connection lost halfway: the agent closed one tab
    /// and no more. It failed as one change, and the list shows what is left.
    @Test func aWorkspaceClosedHalfwayFailsAsOneChange() throws {
        var state = Self.ready()
        let question = try #require(state.closingQuestion(for: Listing.workspace(2)))

        _ = mobileReduce(state: &state, action: .change(.close(question)))

        let first = [Self.known(state).pending[1]].compactMap { $0 }
        let made = Self.events(making: first, in: state)

        loseAndFindTheAgent(of: &state, telling: made)

        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.close, "Attic", .noAnswer)]))
        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(2)]?.tabs == [Listing.tab(5)])
    }

    /// A new workspace given up after the agent made the workspace and before it
    /// made the tab: it failed, and the workspace is closed again if it is empty.
    @Test func aNewWorkspaceGivenUpWithoutItsTabIsClosedAgain() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: nil, directory: nil)))

        let made = Self.events(making: [Self.known(state).pending[1]].compactMap { $0 }, in: state)

        _ = mobileReduce(state: &state, action: .catalog(.unreachable(Self.machine, .notInstalled)))
        _ = mobileReduce(state: &state, action: .catalog(.retry(Self.machine)))
        _ = mobileReduce(state: &state, action: .catalog(.connected(Self.machine, seed: Bench.id(99), build: .tests)))

        for event in made {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        let subscription = Self.known(state).subscription ?? 0
        let close = CatalogRequest.close(id: subscription + 1, workspace: Self.newWorkspace.inCatalog, onlyIfEmpty: true)
        let effects = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .done(id: subscription, revision: 8))))

        #expect(effects == Self.send([close]))
        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.newWorkspace, nil, .noAnswer)]))
    }

    /// A refusal and a loss in one tap: the first reason counts.
    @Test func theFirstReasonCountsWhenTheRestIsGivenUp() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: nil, directory: nil)))
        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .notApplicable(id: 1, "a catalog has at most 128 workspaces"))))

        loseAndFindTheAgent(of: &state)

        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.newWorkspace, nil, .refused(said: "a catalog has at most 128 workspaces"))]))
    }

    /// Leaving the app gives up what was asked, and the return finds what became
    /// of it, as a lost connection does.
    @Test func leavingGivesUpWhatWasAskedAndSaysNothingUntilTheReturn() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(1), to: "left")))
        _ = mobileReduce(state: &state, action: .enteredBackground)

        let request = CatalogRequest.rename(id: 1, workspace: Self.workspace(1), session: Self.session(1), to: "left")

        #expect(Self.known(state).pending.isEmpty)
        #expect(state.changes.asked[Self.one] == [AskedChange(what: .rename, label: "build", open: [:], givenUp: [request])])
        #expect(state.changes.failed == nil)
        #expect(!state.takesChanges(Self.one))

        // Nothing is asked meanwhile.
        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(2), to: "away")))

        #expect(Self.known(state).pending.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.rename, "vim notes.txt", .notConnected)]))
        #expect(state.changes.failures == 1)
    }

    // MARK: The notice

    /// What failed is one value while it is not put away, and what fails meanwhile
    /// is the next one.
    @Test func whatFailedStaysAsItIsUntilItIsPutAway() {
        var state = Self.ready()
        let first = Self.failed(.rename, nil, .gone, id: 1)
        let second = Self.failed(.newTab, nil, .placeGone, id: 2)
        let third = Self.failed(.startAgain, nil, .gone, id: 3)

        expect(.change(.renameTab(Listing.tab(99), to: "x")), on: &state) {
            $0.changes.failed = FailedChanges([first])
            $0.changes.failures = 1
        }

        expect(.change(.newTab(Self.newTab, in: Listing.workspace(99), directory: nil)), on: &state) {
            $0.changes.failedSince = [second]
            $0.changes.failures = 2
        }

        expect(.tab(.startAgain(Listing.tab(99))), on: &state) {
            $0.changes.failedSince = [second, third]
            $0.changes.failures = 3
        }

        expect(.change(.putAwayWhatFailed), on: &state) {
            $0.changes.failed = FailedChanges([second, third])
            $0.changes.failedSince = []
        }

        expect(.change(.putAwayWhatFailed), on: &state) {
            $0.changes.failed = nil
        }

        expect(.change(.putAwayWhatFailed), on: &state)
    }

    /// Two failures that read the same are two: the one that waited behind the
    /// notice is another value than the one put away, so a notice comes for it.
    @Test func twoFailuresThatReadTheSameAreTwo() throws {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(99), to: "x")))
        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(99), to: "x")))

        let first = try #require(state.changes.failed)

        #expect(first == FailedChanges([Self.failed(.rename, nil, .gone, id: 1)]))
        #expect(state.changes.failedSince == [Self.failed(.rename, nil, .gone, id: 2)])

        _ = mobileReduce(state: &state, action: .change(.putAwayWhatFailed))

        let second = try #require(state.changes.failed)

        #expect(second != first)
        #expect(second.id != first.id)
        #expect(second.changes.map(\.what) == first.changes.map(\.what))
        #expect(second.changes.map(\.why) == first.changes.map(\.why))
        #expect(Shown(showing: first) != Shown(showing: second))
    }

    // MARK: A machine that goes

    /// What was asked of a machine that is removed, or is another machine now, is
    /// dropped: its list is never known again.
    @Test func whatWasAskedOfAMachineThatWentIsDropped() {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(1), to: "x")))

        #expect(state.changes.asked[Self.one]?.count == 1)

        var removed = state

        _ = mobileReduce(state: &removed, action: .machines(.remove(Self.one)))

        #expect(removed.changes == ChangesState())

        let elsewhere = MachineDraft.sample(Listing.name, host: "elsewhere.example")

        _ = mobileReduce(state: &state, action: .machines(.change(Self.one, to: elsewhere)))

        #expect(state.changes == ChangesState())
    }

    // MARK: What the code review asked to be held

    /// The last tab of a workspace, moved away by another Zutto while the question
    /// stood: the tab stays where it is, and the workspace it left goes, empty.
    @Test func aLastTabThatWasMovedAwayStaysAndItsWorkspaceGoes() throws {
        var state = Self.ready()
        let gone = try #require(Self.known(state).mirror?.session(Self.session(4)))

        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .session(CatalogEvent.sessionClosedWord, gone, revision: 8))))

        let question = try #require(state.closingQuestion(for: Listing.tab(5)))

        #expect(question.workspace?.id == Listing.workspace(2))

        let move = CatalogRequest.move(id: 40, workspace: Self.workspace(3), session: Self.session(5), to: 0)

        for event in Self.events(making: [move], in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        let close = CatalogRequest.close(id: 1, workspace: Self.workspace(2), onlyIfEmpty: true)

        expect(.change(.close(question)), on: &state, effects: Self.send([close])) {
            $0.catalog?.machines[Self.machine]?.pending = [1: close]
            $0.catalog?.machines[Self.machine]?.asked = 1
            $0.changes.asked = [Self.one: [AskedChange(what: .close, label: "/var/log", open: [1: close])]]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.shownWorkspaces[Listing.workspace(2)] == nil)
        #expect(list.tabs[Listing.tab(5)]?.workspace == Listing.workspace(3))
    }

    /// A tab that is still being started is closed as any: it is in the list, and
    /// the question and the close go by the list, not by what the agent told so far.
    @Test func aTabThatIsStillStartingIsClosed() throws {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newTab(Self.newTab, in: Listing.workspace(3), directory: nil)))

        let question = try #require(state.closingQuestion(for: Self.newTab))

        #expect(question == ClosingQuestion(
            tabs: [ClosingQuestion.Entry(id: Self.newTab, label: Listing.name, running: .unknown)],
            workspace: ClosingQuestion.WorkspaceEntry(id: Listing.workspace(3), label: Listing.name)
        ))

        let effects = mobileReduce(state: &state, action: .change(.close(question)))

        #expect(effects == Self.send([
            .close(id: 2, workspace: Self.workspace(3), session: Self.newTab.session),
            .close(id: 3, workspace: Self.workspace(3), onlyIfEmpty: true),
        ]))
        #expect(state.list(of: Self.one)?.tabs[Self.newTab] == nil)
        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(3)] == nil)
        #expect(state.changes.failed == nil)
    }

    /// A question that names tabs of two machines closes nothing, and one about a
    /// machine that is not listed any more names what is gone.
    @Test func aQuestionOverTwoMachinesOrOfAMachineThatWentClosesNothing() {
        let other = Bench.machineID(2)
        let theirs = ClosingQuestion.Entry(id: WorkspaceTab.ID(machine: other, session: Self.session(1)), label: "theirs", running: .prompt)
        let mine = ClosingQuestion.Entry(id: Listing.tab(1), label: "build", running: .prompt)

        var state = Self.ready()

        expect(.change(.close(ClosingQuestion(tabs: [mine, theirs], workspace: nil))), on: &state) {
            $0.changes.show(Self.failed(.close, nil, .otherMachine))
        }

        state = Self.ready()

        expect(.change(.close(ClosingQuestion(tabs: [theirs], workspace: nil))), on: &state) {
            $0.changes.show(FailedChange(id: 1, machine: other, what: .close, label: "theirs", why: .gone))
        }

        // A question that names nothing asks nothing, and nothing failed.
        expect(.change(.close(ClosingQuestion(tabs: [], workspace: nil))), on: &state)
    }

    /// The tabs of a workspace all moved out of it: the workspace goes too, as when
    /// its last tab is closed, by a request the agent makes only if it finds it
    /// empty. One that keeps a tab stays.
    @Test func aWorkspaceEmptiedByAMoveIsClosedIfItIsEmpty() throws {
        var state = Self.ready()
        let moved = [1, 2, 3, 5].map(Listing.tab)

        let requests: [CatalogRequest] = [
            .move(id: 1, workspace: Self.workspace(4), session: Self.session(1), to: 3),
            .move(id: 2, workspace: Self.workspace(4), session: Self.session(2), to: 4),
            .move(id: 3, workspace: Self.workspace(4), session: Self.session(3), to: 5),
            .move(id: 4, workspace: Self.workspace(4), session: Self.session(5), to: 6),
            .close(id: 5, workspace: Self.workspace(1), onlyIfEmpty: true),
        ]

        expect(.change(.moveTabs(moved, before: nil, in: Listing.workspace(4))), on: &state, effects: Self.send(requests)) {
            $0.catalog?.machines[Self.machine]?.pending = Dictionary(uniqueKeysWithValues: requests.map { ($0.id ?? 0, $0) })
            $0.catalog?.machines[Self.machine]?.asked = 5
            $0.changes.asked = [
                Self.one: [AskedChange(what: .move, label: nil, open: Dictionary(uniqueKeysWithValues: requests.map { ($0.id ?? 0, $0) }))],
            ]
        }

        let list = try #require(state.list(of: Self.one))

        #expect(list.shownWorkspaces[Listing.workspace(4)]?.tabs == [6, 7, 8, 1, 2, 3, 5].map(Listing.tab))
        #expect(list.shownWorkspaces[Listing.workspace(1)] == nil)
        #expect(list.shownWorkspaces[Listing.workspace(2)]?.tabs == [Listing.tab(4)])
        #expect(list.folders[Listing.folder(1)]?.items == [.folder(Listing.folder(2))])
    }

    /// A change of several moves that was given up and made after all is no
    /// failure: its requests are held against the machine's catalog in the order
    /// they were asked, which alone leaves it as it is.
    @Test func severalMovesThatWereGivenUpAndMadeAreNoFailure() {
        for _ in 0..<5 {
            var state = Self.ready()

            _ = mobileReduce(state: &state, action: .change(.moveTabs([1, 2, 3, 5].map(Listing.tab), before: nil, in: Listing.workspace(4))))

            let pending = Self.known(state).pending
            let made = Self.events(making: pending.keys.sorted().compactMap { pending[$0] }, in: state)

            #expect(pending.count == 5)
            #expect(made.count == 5)

            loseAndFindTheAgent(of: &state, telling: made)

            #expect(state.changes == ChangesState())
            #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(4)]?.tabs == [6, 7, 8, 1, 2, 3, 5].map(Listing.tab))
        }

        // Two moves of which the first, made alone on what the two came to, would
        // move a tab again: a split of two panes moved to its workspace's end.
        var split = Self.ready()

        _ = mobileReduce(state: &split, action: .change(.moveTabs([Listing.tab(7)], before: nil, in: Listing.workspace(4))))

        let both = Self.known(split).pending

        #expect(both.count == 2)

        loseAndFindTheAgent(of: &split, telling: Self.events(making: both.keys.sorted().compactMap { both[$0] }, in: split))

        #expect(split.changes == ChangesState())
        #expect(split.list(of: Self.one)?.shownWorkspaces[Listing.workspace(4)]?.tabs == [8, 6, 7].map(Listing.tab))

        // And when the agent made only the first two of them, it failed, once.
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.moveTabs([1, 2, 3, 5].map(Listing.tab), before: nil, in: Listing.workspace(4))))

        let pending = Self.known(state).pending
        let made = Self.events(making: [1, 2].compactMap { pending[$0] }, in: state)

        loseAndFindTheAgent(of: &state, telling: made)

        #expect(state.changes.failed == FailedChanges([Self.failed(.move, nil, .noAnswer)]))
    }

    /// A workspace moved into a folder that another Zutto closed a moment before:
    /// the agent told that first, so the refusal is about a place that is gone.
    @Test func aFolderThatWentMeanwhileIsGone() throws {
        var state = Self.ready()
        let folder = try #require(Self.known(state).mirror?.folder(Self.folder(3)))

        _ = mobileReduce(state: &state, action: .change(.moveItems([.workspace(Listing.workspace(4))], before: nil, in: .folder(Listing.folder(3)))))

        #expect(Self.known(state).pending[1] == .move(id: 1, workspace: Self.workspace(4), into: Self.folder(3), to: 0))

        _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, .folder(CatalogEvent.folderClosedWord, folder, revision: 8))))
        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .notApplicable(id: 1, "no folder \(Self.folder(3))"))))

        #expect(state.changes.failed == FailedChanges([Self.failed(.move, "deploy", .placeGone)]))
    }

    /// The agent makes a new tab in its catalog and starts its holder then. When
    /// the holder does not start, the tab is there, ended, and the agent answers
    /// with why: a failed start, about that tab, and no tab that was not made.
    @Test func aNewTabWhoseSessionDoesNotStartIsAFailedStart() throws {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newTab(Self.newTab, in: Listing.workspace(1), directory: nil)))

        for event in try Self.eventsOfAFailedStart(of: Self.newTab, asked: 1, in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, CatalogReply(id: 1, status: 69, message: "the session did not start"))))

        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.start, Listing.name, .refused(said: "the session did not start"))]))
        #expect(state.list(of: Self.one)?.tabs[Self.newTab]?.phase == .ended(.lost))
        #expect(state.list(of: Self.one)?.shownWorkspaces[Listing.workspace(1)]?.tabs.last == Self.newTab)
    }

    /// The same for a new workspace: the workspace and its tab are there, and the
    /// workspace is not asked to be closed.
    @Test func aNewWorkspaceWhoseSessionDoesNotStartStays() throws {
        var state = Self.ready()

        _ = mobileReduce(state: &state, action: .change(.newWorkspace(Self.newWorkspace, tab: Self.newTab, in: nil, directory: nil)))

        for event in Self.events(making: [Self.known(state).pending[1]].compactMap { $0 }, in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        _ = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, .done(id: 1, revision: 8))))

        for event in try Self.eventsOfAFailedStart(of: Self.newTab, asked: 2, in: state) {
            _ = mobileReduce(state: &state, action: .catalog(.told(Self.machine, event)))
        }

        let effects = mobileReduce(state: &state, action: .catalog(.replied(Self.machine, CatalogReply(id: 2, status: 69))))

        // Nothing but the library's own subscribing again: no close of the workspace.
        #expect(effects == Self.send([.subscribe(id: 3, since: 0)]))
        #expect(Self.known(state).pending.isEmpty)
        #expect(state.changes.asked.isEmpty)
        #expect(state.changes.failed == FailedChanges([Self.failed(.start, Listing.name, .refused(said: "status 69"))]))
        #expect(state.list(of: Self.one)?.shownWorkspaces[Self.newWorkspace]?.tabs == [Self.newTab])
    }

    /// What the agent tells when it made a session and its holder did not start:
    /// the session added, and ended.
    private static func eventsOfAFailedStart(of tab: WorkspaceTab.ID, asked request: Int, in state: MobileState) throws -> [CatalogEvent] {
        var catalog = try #require(known(state).mirror)
        let create = try #require(known(state).pending[request])
        let added = catalog.apply(create, socketFolder: "/tmp/zutto").events
        let ended = catalog.end(session: tab.session)

        return added + [try #require(ended)]
    }

    /// A name that begins with more blanks than a name is long is trimmed before
    /// it is cut, and so is asked; and the sentence of no change at all.
    @Test func aNameIsTrimmedBeforeItIsCut() {
        var state = Self.ready()
        let typed = String(repeating: " ", count: CatalogLimits.textBytes + 20) + "deploy"
        let effects = mobileReduce(state: &state, action: .change(.renameTab(Listing.tab(2), to: typed)))

        #expect(effects == Self.send([.rename(id: 1, workspace: Self.workspace(1), session: Self.session(2), to: "deploy")]))
        #expect(String(localized: FailedChanges([]).explanation) == "No change failed.")
        #expect(FailedChanges([]).id == 0)
    }

    // MARK: Settings

    /// The phone tells no machine any of its settings, and above all no empty list
    /// of programs that come back: on a Linux machine whoever told last wins, so it
    /// would empty the Mac's. Every request the engine makes for every change is
    /// looked at, as it is written.
    @Test func noChangeTellsAMachineSettings() throws {
        var requests: [CatalogRequest] = []
        var state = Self.ready()

        let question = try #require(state.closingQuestion(for: Listing.workspace(2)))

        let actions = Self.everyChange.map { $0.action } + [
            .change(.close(question)),
            .change(.moveTabs([Listing.tab(3)], before: Listing.tab(6), in: Listing.workspace(4))),
            .change(.moveItems([.folder(Listing.folder(3))], before: nil, in: .folder(Listing.folder(1)))),
        ]

        for action in actions {
            for case .catalog(.send(_, let request)) in mobileReduce(state: &state, action: action) {
                requests.append(request)
            }
        }

        #expect(requests.count >= 10)
        #expect(requests.allSatisfy { $0.settings == nil })
        #expect(requests.allSatisfy { $0.ask != CatalogRequest.settingsWord })

        for request in requests {
            let line = String(decoding: DaemonLine.encoded(request), as: UTF8.self)

            #expect(!line.contains(CatalogSettings.restoreProgramsKey))
            #expect(!line.contains("settings"))
        }
    }
}

nonisolated extension ChangesState {
    /// As after these changes failed, the first of their run, and are shown.
    fileprivate mutating func show(_ changes: FailedChange...) {
        failed = FailedChanges(changes)
        failures = changes.last?.id ?? failures
    }
}

nonisolated extension Shown {
    /// What the objects say with nothing but this notice.
    fileprivate init(showing failed: FailedChanges) {
        self.init()
        self.failed = failed
    }
}
