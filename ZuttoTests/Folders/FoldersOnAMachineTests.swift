//
//  FoldersOnAMachineTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Folders of a machine in the list, whose catalog has the same ids as this Mac's, as
/// a clone of one disk has: every folder is its machine's, in the sidebar, in a
/// workspace's menu, among the rows a workspace is dragged in, in what is asked and of
/// whom, and in the layout.
///
/// The window (`CatalogWindowSamples.foldersOnBoth()`): this Mac's Work (1), Lab (2),
/// Infra with Play (3) and Build (4); the Mac "Work"'s Work (5), Lab (6), Infra with
/// Play (7) and Build (8); both with the empty folder Empty.
struct FoldersOnAMachineTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
    private static let macEmpty = WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)

    @Test func theMachinesGroupHasItsOwnFolders() throws {
        let state = S.foldersOnBoth()
        let section = try #require(L.section(state))
        let contents = section.folders.map { $0.workspaces.map(\.id) }

        #expect(section.workspaces.map(\.id) == [5, 6])
        #expect(section.folders.map(\.id) == [Self.macInfra, Self.macEmpty])
        #expect(contents == [[7, 8], []])
        #expect(section.takesNewFolders)
    }

    /// A Mac's workspace is offered its own catalog's folders, never this Mac's of the
    /// same ids.
    @Test func aWorkspacesMenuOffersItsMachinesFoldersAlone() {
        let state = S.foldersOnBoth()

        #expect(state.folderMenus[5]?.folders.map(\.id) == [Self.macInfra, Self.macEmpty])
        #expect(state.folderMenus[7]?.folders.map(\.id) == [Self.macEmpty])
        #expect(state.folderMenus[1]?.folders.map(\.id) == [S.infra, S.emptyFolder])
    }

    /// A drag within the Mac's folder is asked of the Mac's agent, by the place among
    /// that folder's workspaces; this Mac's are left as they are.
    @Test func aDragWithinTheMachinesFolderIsAskedOfItsAgent() {
        var state = S.foldersOnBoth()
        let rows = SidebarRowsID(section: .machine(L.work.id), folder: S.infraID)
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([8], before: 7, in: rows))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, workspace: S.buildID, to: 0)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.workspaces.filter { $0.machine == L.work.id }.map(\.id) == [5, 6, 8, 7])
        #expect(state.workspaces.filter { $0.machine == nil }.map(\.id) == [1, 2, 3, 4])
    }

    /// A drop of this Mac's workspace among the Mac's rows moves nothing.
    @Test func aDropAmongAnotherMachinesRowsMovesNothing() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([3], before: 7, in: SidebarRowsID(section: .machine(L.work.id), folder: S.infraID)))

        #expect(S.sent(effects).isEmpty)
    }

    /// Nor on the row of the Mac's folder of the same id as this Mac's.
    @Test func aDropOnAnotherMachinesFolderRowMovesNothing() {
        var state = S.foldersOnBoth()

        expect(.folder(Self.macInfra, .workspacesDropped([3])), on: &state)
        expect(.folder(Self.macEmpty, .workspacesDropped([2])), on: &state)
    }

    @Test func aMoveToFolderIsAskedOfTheWorkspacesMachine() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .workspace(6, .moveToFolder(S.emptyFolderID)))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, workspace: S.labID, into: S.emptyFolderID, to: 0)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.workspaces[id: 6]?.folder == S.emptyFolderID)
        #expect(state.workspaces[id: 2]?.folder == nil)
    }

    @Test func aNewFolderOnTheMachinesHeaderIsAskedOfItsAgent() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .machine(.machine(L.work.id), .newFolderRequested))

        let effects = workspacesReduce(state: &state, action: .newFolderNamed("Ops"))
        let sent = S.sent(effects, to: L.mac)

        #expect(sent.map(\.ask) == [CatalogRequest.createWord])
        #expect(sent.first?.name == "Ops")
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.folders.filter { $0.id.machine == L.mac }.map(\.name) == ["Infra", "Empty", "Ops"])
    }

    /// A collapsed folder is the machine's, and kept in the layout under its name.
    @Test func aMachinesCollapsedFolderIsItsOwnInTheLayout() {
        var state = S.foldersOnBoth()

        state.collapsedFolders = [Self.macInfra]

        #expect(state.savedView(of: L.mac).collapsedFolders == [S.infraID])
        #expect(state.savedView(of: .thisMac).collapsedFolders == nil)
    }

    /// The layout's collapsed folders of a machine are taken at its first mirror, by
    /// its name, and this Mac's folders of the same ids stay as they are.
    @Test func theLayoutsCollapsedFoldersAreTakenByTheMachinesName() {
        var state = S.foldersWindow()

        state.savedCatalogViews = [SavedCatalogView(machine: L.work.id, collapsedFolders: [S.infraID])]
        state.remotes.machines = [L.work]
        state.catalog.machines[L.mac] = MachineCatalog(subscription: 1, asked: 1, seed: L.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(L.mac, .snapshot(S.withFolders()))))

        #expect(state.collapsedFolders == [Self.macInfra])
    }

    /// The machine that leaves the list takes its folders along; this Mac's stay.
    @Test func aMachineThatLeavesTakesItsFoldersAlong() {
        var state = S.foldersOnBoth()

        state.collapsedFolders = [Self.macInfra, S.infra]
        _ = state.endCatalog(of: L.mac)

        #expect(state.folders.map(\.id) == [S.infra, S.emptyFolder])
        #expect(state.collapsedFolders == [S.infra])
    }
}
