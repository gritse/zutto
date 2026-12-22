//
//  FoldersDragTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Workspaces and folders dropped at a place of the sidebar: among the rows of a folder or
/// of the top level, or last there, asked as one `move` for each, with the folder it goes
/// to and its index among both kinds. Nothing moves across machines, to a place that is
/// gone, or while the agent does not answer. Where a drag may land at all is
/// `SidebarDropRuleTests`'.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1, selected), Lab (2),
/// Infra with Play (3) and Build (4), and the empty folder Empty.
struct FoldersDragTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static let workID = CatalogSamples.workspaceID
    private static let gone = WorkspaceFolder.ID(machine: .thisMac, folder: "7E0F1A2B-3C4D-4E5F-8A6B-000000000099")

    /// What is asked for a drop, and how the sidebar is after it.
    private static func dropped(_ ids: [SidebarRowID], _ folder: String? = nil, before: SidebarRowID? = nil) -> (sent: [CatalogRequest], outline: String) {
        var state = S.foldersWindow()
        let place = SidebarPlace(section: .thisMac, folder: folder, before: before)
        let effects = workspacesReduce(state: &state, action: .sidebarItemsMoved(ids, to: place))

        return (S.sent(effects), state.sidebarOutline)
    }

    // MARK: A workspace

    @Test func aWorkspaceDroppedAmongAFoldersRowsLandsThere() {
        let drop = Self.dropped([.workspace(2)], S.infraID, before: .workspace(4))

        #expect(drop.sent == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 1)])
        #expect(drop.outline == "Work Infra(Play Lab Build) Empty()")
    }

    @Test func aWorkspaceDroppedOnAFolderIsItsLast() {
        let full = Self.dropped([.workspace(2)], S.infraID)
        let empty = Self.dropped([.workspace(3)], S.emptyFolderID)

        #expect(full.sent == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(full.outline == "Work Infra(Play Build Lab) Empty()")
        #expect(empty.sent == [.move(id: 2, workspace: S.otherWorkspaceID, into: S.emptyFolderID, to: 0)])
        #expect(empty.outline == "Work Lab Infra(Build) Empty(Play)")
    }

    @Test func aWorkspaceDroppedBetweenTwoFoldersLandsThere() {
        let loose = Self.dropped([.workspace(1)], before: .folder(S.emptyFolder))
        let inside = Self.dropped([.workspace(3)], before: .folder(S.emptyFolder))

        #expect(loose.sent == [.move(id: 2, workspace: Self.workID, into: nil, to: 2)])
        #expect(loose.outline == "Lab Infra(Play Build) Work Empty()")
        #expect(inside.sent == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 3)])
        #expect(inside.outline == "Work Lab Infra(Build) Play Empty()")
    }

    @Test func aWorkspaceDroppedLastIsBelowTheFolders() {
        let drop = Self.dropped([.workspace(1)])

        #expect(drop.sent == [.move(id: 2, workspace: Self.workID, into: nil, to: 3)])
        #expect(drop.outline == "Lab Infra(Play Build) Empty() Work")
    }

    @Test func aWorkspaceDroppedOnItsOwnFolderIsItsLast() {
        let drop = Self.dropped([.workspace(3)], S.infraID)

        #expect(drop.sent == [.move(id: 2, workspace: S.otherWorkspaceID, into: S.infraID, to: 1)])
        #expect(drop.outline == "Work Lab Infra(Build Play) Empty()")
    }

    // MARK: A folder

    @Test func aFolderDroppedBetweenTwoWorkspacesLandsThere() {
        let drop = Self.dropped([.folder(S.infra)], before: .workspace(2))

        #expect(drop.sent == [.move(id: 2, folder: S.infraID, into: nil, to: 1)])
        #expect(drop.outline == "Work Infra(Play Build) Lab Empty()")
    }

    @Test func aFolderDroppedFirstAndLast() {
        let first = Self.dropped([.folder(S.emptyFolder)], before: .workspace(1))
        let last = Self.dropped([.folder(S.infra)])

        #expect(first.sent == [.move(id: 2, folder: S.emptyFolderID, into: nil, to: 0)])
        #expect(first.outline == "Empty() Work Lab Infra(Play Build)")
        #expect(last.sent == [.move(id: 2, folder: S.infraID, into: nil, to: 3)])
        #expect(last.outline == "Work Lab Empty() Infra(Play Build)")
    }

    // MARK: Several

    /// Those that are there already come first, and then those from elsewhere, each part
    /// in the order they are listed in, whatever the drag had.
    @Test func severalLandTogether() {
        let into = Self.dropped([.workspace(4), .workspace(2)], S.infraID, before: .workspace(3))
        let out = Self.dropped([.workspace(4), .folder(S.emptyFolder), .workspace(3)], before: .workspace(1))

        #expect(into.sent == [
            .move(id: 2, workspace: S.buildID, into: S.infraID, to: 0),
            .move(id: 3, workspace: S.labID, into: S.infraID, to: 1),
        ])
        #expect(into.outline == "Work Infra(Build Lab Play) Empty()")
        #expect(out.outline == "Empty() Play Build Work Lab Infra()")
    }

    /// Another machine's among the dragged ones is left out: the rest move.
    @Test func severalLeaveOutAnotherMachines() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2, 6], before: nil, folder: S.infraID))

        #expect(S.sent(effects, to: .thisMac) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(S.sent(effects, to: L.mac).isEmpty)
    }

    // MARK: The line

    /// Every move names the folder it goes to, also the one the item is in, and the top
    /// level as an empty one: `folder` beside a workspace, `parent` beside a folder.
    @Test func theMovesAreWrittenWithTheirFolder() {
        let within = Self.dropped([.workspace(4)], S.infraID, before: .workspace(3)).sent
        let out = Self.dropped([.workspace(3)], before: .workspace(1)).sent
        let folder = Self.dropped([.folder(S.infra)], before: .workspace(1)).sent

        #expect(within.map(Self.line) == [#"{"ask":"move","folder":"\#(S.infraID)","id":2,"index":0,"workspace":"\#(S.buildID)"}"#])
        #expect(out.map(Self.line) == [#"{"ask":"move","folder":"","id":2,"index":0,"workspace":"\#(S.otherWorkspaceID)"}"#])
        #expect(folder.map(Self.line) == [#"{"ask":"move","folder":"\#(S.infraID)","id":2,"index":0,"parent":""}"#])
    }

    private static func line(_ request: CatalogRequest) -> String {
        String(decoding: DaemonLine.encoded(request).dropLast(), as: UTF8.self)
    }

    // MARK: Nothing moves

    /// Where it is already, in every way to say it, itself to go before too.
    @Test(arguments: [
        (.workspace(1), nil, .workspace(1)),
        (.workspace(1), nil, .workspace(2)),
        (.workspace(2), nil, .folder(S.infra)),
        (.workspace(4), S.infraID, nil),
        (.workspace(3), S.infraID, .workspace(4)),
        (.folder(S.infra), nil, .folder(S.infra)),
        (.folder(S.infra), nil, .folder(S.emptyFolder)),
        (.folder(S.emptyFolder), nil, nil),
    ] as [(SidebarRowID, String?, SidebarRowID?)])
    func whereItIsAlready(id: SidebarRowID, folder: String?, before: SidebarRowID?) {
        #expect(Self.dropped([id], folder, before: before).sent.isEmpty)
    }

    /// A folder that is gone, a row that is not where the place says, and nothing dragged
    /// that is there.
    @Test(arguments: [
        ([.workspace(2)], Self.gone.folder, nil),
        ([.workspace(2)], nil, .workspace(3)),
        ([.workspace(1)], S.emptyFolderID, .workspace(4)),
        ([.workspace(1)], nil, .workspace(99)),
        ([.folder(S.emptyFolder)], nil, .folder(Self.gone)),
        ([.folder(Self.gone)], nil, .workspace(1)),
        ([.workspace(99)], S.infraID, nil),
        ([.section(.thisMac)], nil, .workspace(2)),
        ([], S.infraID, nil),
    ] as [([SidebarRowID], String?, SidebarRowID?)])
    func aPlaceOrAnItemThatIsNotThere(ids: [SidebarRowID], folder: String?, before: SidebarRowID?) {
        var state = S.foldersWindow()

        expect(.sidebarItemsMoved(ids, to: SidebarPlace(section: .thisMac, folder: folder, before: before)), on: &state)
    }

    /// The two machines have the same ids of the catalog: what is one's goes nowhere in
    /// the other's group, nor before a row of it.
    @Test(arguments: [
        ([.workspace(2)], SidebarPlace(section: .machine(L.work.id), folder: S.infraID, before: .workspace(7))),
        ([.workspace(2)], SidebarPlace(section: .machine(L.work.id), folder: S.emptyFolderID)),
        ([.workspace(3)], SidebarPlace(section: .machine(L.work.id))),
        ([.workspace(6)], SidebarPlace(section: .thisMac, folder: S.infraID, before: .workspace(3))),
        ([.workspace(6)], SidebarPlace(section: .thisMac)),
        ([.folder(S.emptyFolder)], SidebarPlace(section: .machine(L.work.id), before: .workspace(5))),
        ([.folder(S.emptyFolder)], SidebarPlace(section: .thisMac, before: .folder(WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)))),
    ] as [([SidebarRowID], SidebarPlace)])
    func acrossMachines(ids: [SidebarRowID], place: SidebarPlace) {
        var state = S.foldersOnBoth()

        expect(.sidebarItemsMoved(ids, to: place), on: &state)
    }

    @Test func whileTheAgentDoesNotAnswer() {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        expect(.moveWorkspaces([2], before: 4, folder: S.infraID), on: &state)
        expect(.dropFolder(S.infra, before: .workspace(1)), on: &state)
    }

    // MARK: On a Mac in the list

    @Test func aMacsItemsAreAskedOfItsAgentAlone() {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let workspace = workspacesReduce(state: &state, action: .dropWorkspaces([6], on: macInfra))
        let folder = workspacesReduce(state: &state, action: .dropFolder(macInfra, before: .workspace(5)))

        #expect(S.sent(workspace, to: L.mac) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(S.sent(folder, to: L.mac) == [.move(id: 3, folder: S.infraID, into: nil, to: 0)])
        #expect(S.sent(workspace + folder, to: .thisMac).isEmpty)
        #expect(state.workspaces.filter { $0.machine == L.work.id }.map(\.id) == [7, 8, 6, 5])
        #expect(state.workspaces.filter { $0.machine == nil }.map(\.id) == [1, 2, 3, 4])
    }

    // MARK: Another Zutto at the same moment

    /// The other Zutto deletes the folder before the agent reads the move within it: the
    /// agent refuses the move, which names the folder, and the window subscribes again.
    /// Without the name, the index would count what is at the top level.
    @Test func aMoveWithinAFolderThatIsDeletedMeanwhileIsRefused() throws {
        var state = S.foldersWindow()
        var agent = S.withFolders()
        let sent = S.sent(workspacesReduce(state: &state, action: .moveWorkspaces([4], before: 3, folder: S.infraID)))
        let move = try #require(sent.first)

        _ = agent.apply(.close(id: 1, folder: S.infraID), socketFolder: "")

        let before = agent
        let reply = agent.apply(move, socketFolder: "").reply

        #expect(reply.status == CatalogReply.notApplicableStatus)
        #expect(agent == before)
        #expect(S.sent(workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, reply)))) == [.subscribe(id: 3, since: 0)])
    }

    /// The other Zutto takes the workspace out of the folder, or puts the folder into
    /// another: the move puts it where the person saw it go, not at that index elsewhere.
    @Test func aMoveOfWhatIsMovedMeanwhileEndsWhereThePersonPutIt() throws {
        var state = S.foldersWindow()
        var agent = S.withFolders()
        let workspace = S.sent(workspacesReduce(state: &state, action: .moveWorkspaces([4], before: 3, folder: S.infraID)))
        let folder = S.sent(workspacesReduce(state: &state, action: .folder(S.emptyFolder, .moveUp(.menu))))

        _ = agent.apply(.move(id: 1, workspace: S.buildID, into: nil, to: 0), socketFolder: "")
        _ = agent.apply(.move(id: 2, folder: S.emptyFolderID, into: S.infraID, to: 0), socketFolder: "")

        for request in workspace + folder {
            #expect(agent.apply(request, socketFolder: "").reply.status == 0)
        }

        #expect(agent.workspace(S.buildID)?.folder == S.infraID)
        #expect(agent.siblings(in: S.infraID).map(\.id) == [S.buildID, S.otherWorkspaceID])
        #expect(agent.siblings(in: nil).map(\.id) == [Self.workID, S.labID, S.emptyFolderID, S.infraID])
    }

    // MARK: The old view

    /// This Mac's workspaces of the old view have no agent and no folders: they change
    /// their order in the window alone.
    @Test func theOldViewReordersItsWorkspaces() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        expect(.moveWorkspaces([3], before: 1), on: &state) {
            $0.workspaces = [$0.workspaces[2], $0.workspaces[0], $0.workspaces[1]]
        }
        expect(.moveWorkspaces([1], before: 1), on: &state)
        expect(.moveWorkspaces([3, 1], before: 3), on: &state)
        expect(.moveWorkspaces([3], before: nil, folder: S.infraID), on: &state)
        expect(.moveWorkspaces([3], before: 1, folder: S.infraID), on: &state)
        expect(.sidebarItemsMoved([.workspace(3)], to: SidebarPlace(section: .thisMac, before: .folder(S.infra))), on: &state)
    }

    /// This Mac in the old view has no folders, and a Mac in the list moves its own.
    @Test func theOldViewMovesAListedMachinesFolders() {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)

        state.layoutPhase = .loaded
        state.remotes.machines = [L.work]
        state.catalog.machines[L.mac] = MachineCatalog(subscription: 1, asked: 1, seed: L.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(L.mac, .snapshot(S.withFolders()))))
        workspacesReduce(state: &state, action: .catalog(.replied(L.mac, .done(id: 1, revision: 3))))

        expect(.dropFolder(S.infra, before: nil), on: &state)
        expect(.dropWorkspaces([1], on: macInfra), on: &state)

        let effects = workspacesReduce(state: &state, action: .dropFolder(macInfra, before: nil))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, folder: S.infraID, into: nil, to: 3)])
        #expect(state.sidebarOutline == "?")
    }

    // MARK: Selection, collapsed folders and the list

    /// The selected workspace keeps its id, its selection and its tabs: nothing but the
    /// ask and the mirror comes of it, and no terminal is given the keyboard.
    @Test func theSelectedWorkspaceStaysSelected() {
        var state = S.foldersWindow()
        let before = state.workspaces[id: 1]
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([1], before: 4, folder: S.infraID))

        #expect(!effects.contains { if case .tabs = $0 { true } else { false } })
        #expect(state.selection == 1)
        #expect(state.workspaces[id: 1]?.tabs == before?.tabs)
        #expect(state.workspaces[id: 1]?.selectedTab == before?.selectedTab)
        #expect(state.workspaces[id: 1]?.catalog == before?.catalog)
    }

    @Test func theSelectedWorkspaceDroppedOnACollapsedFolderExpandsIt() {
        var state = S.foldersWindow()

        state.collapsedFolders = [S.infra, S.emptyFolder]
        workspacesReduce(state: &state, action: .dropWorkspaces([1], on: S.infra))

        #expect(state.collapsedFolders == [S.emptyFolder])
    }

    /// The folder stays collapsed for another workspace, and its dot and count take it in.
    @Test func anotherWorkspaceDroppedOnACollapsedFolderLeavesItCollapsed() throws {
        var state = S.foldersWindow()

        if let tab = state.workspaces[id: 2]?.tabs.first?.id {
            state.workspaces[id: 2]?.tabs[id: tab]?.status = .claudeCode(.blocked)
        }

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .dropWorkspaces([2], on: S.infra))

        let infra = try #require(state.sidebarSections.first?.folders.first)

        #expect(state.collapsedFolders == [S.infra])
        #expect(infra.everyWorkspace.map(\.id) == [3, 4, 2])
        #expect(infra.signal == .needsInput)
        #expect(infra.needsInputCount == 1)
    }

    /// A folder dropped elsewhere takes what is in it along, the selection too, and stays
    /// collapsed.
    @Test func aCollapsedFolderIsDroppedAsItIs() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .folder(S.infra, .setExpanded(false)))
        workspacesReduce(state: &state, action: .dropFolder(S.infra, before: .workspace(1)))

        #expect(state.sidebarOutline == "Infra(Play Build) Work Lab Empty()")
        #expect(state.collapsedFolders == [S.infra])
        #expect(state.selection == 3)
    }

    /// The set of folders is the same, so the list is not made anew, and a rename
    /// popover that is up stays counted.
    @Test func aDropKeepsTheList() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .workspace(1, .renameBegan))

        let list = state.sidebarListID
        let popovers = state.renamePopovers

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 4, folder: S.infraID))
        workspacesReduce(state: &state, action: .dropFolder(S.emptyFolder, before: .workspace(1)))

        #expect(state.sidebarListID == list)
        #expect(state.renamePopovers == popovers)
    }
}
