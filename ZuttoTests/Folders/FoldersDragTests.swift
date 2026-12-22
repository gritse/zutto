//
//  FoldersDragTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A workspace dragged into a folder, out of one or from one to another: between the
/// rows where it lands, asked as one `move` with the folder, by its place among the new
/// rows, onto a folder's row, which takes it as its last, or onto the group's header,
/// which makes it the last loose one. Nothing moves across machines, into a folder
/// that is gone, or while the agent does not answer. The selection, the collapsed
/// folders and the list follow as with the menu.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1, selected), Lab (2),
/// and Infra with Play (3) and Build (4), and the empty folder Empty.
struct FoldersDragTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static let loose = SidebarRowsID(section: .thisMac)
    private static let infraRows = SidebarRowsID(section: .thisMac, folder: S.infraID)
    private static let emptyRows = SidebarRowsID(section: .thisMac, folder: S.emptyFolderID)
    private static let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)

    // MARK: Into a folder

    @Test func aLooseWorkspaceDroppedBetweenAFoldersRowsLandsThere() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 4, in: Self.infraRows))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 1)])
        #expect(state.workspaces.map(\.id) == [1, 3, 2, 4])
        #expect(state.workspaces[id: 2]?.folder == S.infraID)
    }

    @Test func aLooseWorkspaceDroppedAtTheEndOfAFolderIsItsLast() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil, in: Self.infraRows))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(state.workspaces.map(\.id) == [1, 3, 4, 2])
    }

    @Test func aLooseWorkspaceDroppedIntoAnEmptyFolderIsItsFirst() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil, in: Self.emptyRows))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.labID, into: S.emptyFolderID, to: 0)])
        #expect(state.workspaces[id: 2]?.folder == S.emptyFolderID)
    }

    // MARK: Out of a folder

    @Test func aWorkspaceDroppedBetweenTheLooseRowsLeavesItsFolder() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([3], before: 1, in: Self.loose))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 0)])
        #expect(state.workspaces.map(\.id) == [3, 1, 2, 4])
        #expect(state.workspaces[id: 3]?.folder == nil)
    }

    /// The last loose place, just above the first folder, is the loose ones' end.
    @Test func aWorkspaceDroppedAtTheEndOfTheLooseOnesIsTheLastOfThem() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([3], before: nil, in: Self.loose))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 2)])
        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.workspaces[id: 3]?.folder == nil)
    }

    /// A folder left with one workspace, and then with none, stays.
    @Test func aFolderEmptiedByDragsStays() throws {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .moveWorkspaces([3], before: nil, in: Self.loose))

        #expect(try #require(state.sidebarSections.first).folders.first?.workspaces.map(\.id) == [4])

        workspacesReduce(state: &state, action: .moveWorkspaces([4], before: nil, in: Self.loose))

        let section = try #require(state.sidebarSections.first)

        #expect(state.folders.map(\.id) == [S.infra, S.emptyFolder])
        #expect(section.folders.map { $0.workspaces.map(\.id) } == [[], []])
        #expect(section.workspaces.map(\.id) == [1, 2, 3, 4])
    }

    // MARK: From folder to folder

    @Test func aWorkspaceDroppedIntoAnotherFolderMovesThere() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([3], before: nil, in: Self.emptyRows))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: S.emptyFolderID, to: 0)])
        #expect(state.workspaces[id: 3]?.folder == S.emptyFolderID)
        #expect(state.workspaces.map(\.id) == [1, 2, 4, 3])
    }

    // MARK: The line

    /// A move into a folder names it, and one out of a folder names none, as the
    /// agent's words have it; one within its rows names no folder at all.
    @Test func theMovesAreWrittenWithTheirFolder() {
        var state = S.foldersWindow()
        let into = S.sent(workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 4, in: Self.infraRows)))
        let out = S.sent(workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil, in: Self.loose)))
        let within = S.sent(workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 1, in: Self.loose)))

        #expect(into.map(Self.line) == [#"{"ask":"move","folder":"\#(S.infraID)","id":2,"index":1,"workspace":"\#(S.labID)"}"#])
        #expect(out.map(Self.line) == [#"{"ask":"move","folder":"","id":3,"index":1,"workspace":"\#(S.labID)"}"#])
        #expect(within.map(Self.line) == [#"{"ask":"move","id":4,"index":0,"workspace":"\#(S.labID)"}"#])
    }

    private static func line(_ request: CatalogRequest) -> String {
        String(decoding: DaemonLine.encoded(request).dropLast(), as: UTF8.self)
    }

    // MARK: Nothing moves

    /// Nothing moves in front of a workspace that is not among the rows of the drop.
    @Test(arguments: [
        ([2], 3 as Int?, nil as String?),
        ([3], 1, S.infraID),
        ([1], 4, S.emptyFolderID),
    ])
    func aDropBeforeAWorkspaceOfOtherRowsMovesNothing(ids: [Int], target: Int?, folder: String?) {
        var state = S.foldersWindow()

        expect(.moveWorkspaces(ids, before: target, in: SidebarRowsID(section: .thisMac, folder: folder)), on: &state)
    }

    /// A drop reported for a folder the catalog does not have is not asked, as the
    /// agent would refuse it.
    @Test func aDropIntoAFolderThatIsGoneMovesNothing() {
        var state = S.foldersWindow()

        expect(.moveWorkspaces([2], before: nil, in: SidebarRowsID(section: .thisMac, folder: "7E0F1A2B-3C4D-4E5F-8A6B-000000000099")), on: &state)
    }

    /// This Mac's workspace among a Mac's rows, or into its folder, and the other way
    /// round, with the same ids on both, moves nothing on either.
    @Test(arguments: [
        ([2], 7 as Int?, SidebarRowsID(section: .machine(L.work.id), folder: S.infraID)),
        ([2], nil, SidebarRowsID(section: .machine(L.work.id), folder: S.emptyFolderID)),
        ([3], nil, SidebarRowsID(section: .machine(L.work.id))),
        ([6], 3, SidebarRowsID(section: .thisMac, folder: S.infraID)),
        ([7], nil, SidebarRowsID(section: .thisMac)),
        ([6], nil, SidebarRowsID(section: .thisMac, folder: S.emptyFolderID)),
    ])
    func aDropAcrossMachinesMovesNothing(ids: [Int], target: Int?, rows: SidebarRowsID) {
        var state = S.foldersOnBoth()

        expect(.moveWorkspaces(ids, before: target, in: rows), on: &state)
    }

    @Test func nothingMovesWhileTheAgentDoesNotAnswer() {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        expect(.moveWorkspaces([2], before: 4, in: Self.infraRows), on: &state)
        expect(.folder(S.infra, .workspacesDropped([2])), on: &state)
    }

    /// The old view's This Mac has no folders: rows of a folder there match nothing.
    @Test func theOldViewMovesNothingIntoAFolder() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        expect(.moveWorkspaces([2], before: nil, in: SidebarRowsID(section: .thisMac, folder: S.infraID)), on: &state)
        expect(.moveWorkspaces([2], before: 1, in: SidebarRowsID(section: .thisMac, folder: S.infraID)), on: &state)
    }

    // MARK: Several dragged

    /// Those of the rows already and those that come in end before the anchor, those
    /// already there first, each asked by its index once the ones before it moved.
    @Test func severalDraggedLandBeforeTheAnchorMembersFirst() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([4, 2], before: 3, in: Self.infraRows))

        #expect(S.sent(effects) == [
            .move(id: 2, workspace: S.buildID, to: 0),
            .move(id: 3, workspace: S.labID, into: S.infraID, to: 1),
        ])
        #expect(state.workspaces.map(\.id) == [1, 4, 2, 3])
    }

    @Test func severalDraggedOutLandInTheirWindowsOrder() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([4, 3], before: 2, in: Self.loose))

        #expect(S.sent(effects) == [
            .move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 1),
            .move(id: 3, workspace: S.buildID, into: nil, to: 2),
        ])
        #expect(state.workspaces.map(\.id) == [1, 3, 4, 2])
    }

    /// Another machine's workspace among the dragged ones is left out: the rest move.
    @Test func severalDraggedLeaveOutAnotherMachinesWorkspace() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([2, 6], before: nil, in: Self.infraRows))

        #expect(S.sent(effects, to: .thisMac) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(S.sent(effects, to: L.mac).isEmpty)
        #expect(state.workspaces[id: 6]?.folder == nil)
    }

    // MARK: A folder's row

    @Test func aWorkspaceDroppedOnAFoldersRowIsItsLast() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .workspacesDropped([2])))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(state.workspaces.map(\.id) == [1, 3, 4, 2])
    }

    @Test func aWorkspaceDroppedOnItsOwnFoldersRowIsItsLast() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .workspacesDropped([3])))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, to: 1)])
        #expect(state.workspaces.map(\.id) == [1, 2, 4, 3])
    }

    @Test func theLastOfAFolderDroppedOnItsRowAsksNothing() {
        var state = S.foldersWindow()

        expect(.folder(S.infra, .workspacesDropped([4])), on: &state)
    }

    @Test func aDropOnAFolderThatIsGoneMovesNothing() {
        var state = S.foldersWindow()

        expect(.folder(WorkspaceFolder.ID(machine: .thisMac, folder: "7E0F1A2B-3C4D-4E5F-8A6B-000000000099"), .workspacesDropped([2])), on: &state)
    }

    /// A folder's row takes its own machine's workspaces alone, also where the ids of
    /// the two catalogs are the same.
    @Test(arguments: [
        (S.infra, [6]),
        (S.emptyFolder, [7]),
        (Self.macInfra, [2]),
        (WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID), [3]),
    ])
    func aFoldersRowTakesNoWorkspaceOfAnotherMachine(folder: WorkspaceFolder.ID, ids: [Int]) {
        var state = S.foldersOnBoth()

        expect(.folder(folder, .workspacesDropped(ids)), on: &state)
    }

    @Test func aDropOnAMachinesFolderIsAskedOfItsAgentAlone() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .folder(Self.macInfra, .workspacesDropped([6])))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, workspace: S.labID, into: S.infraID, to: 2)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.workspaces.filter { $0.machine == L.work.id }.map(\.id) == [5, 7, 8, 6])
        #expect(state.workspaces.filter { $0.machine == nil }.map(\.id) == [1, 2, 3, 4])
    }

    // MARK: A group's header

    /// `withFolders()` with Work and Lab in the folder Empty: This Mac's group has no
    /// loose workspace.
    private static func noLooseWindow() -> WorkspacesState {
        var catalog = S.withFolders()

        for index in catalog.items.indices where catalog.items[index].workspace != nil && catalog.items[index].parent == nil {
            catalog.items[index].parent = S.emptyFolderID
        }

        return S.mirrored(catalog)
    }

    /// The header takes a drop only while the group has no loose workspace and one in a
    /// folder, where the list has no place between rows to drop that one out of its
    /// folder, and its agent answers; never in the old view. Otherwise, an empty group
    /// too, the place over the header is the end of the group above.
    @Test func theHeaderTakesDropsOnlyWithNoLooseWorkspace() throws {
        var state = Self.noLooseWindow()
        var emptyMac = S.foldersOnBoth()
        var empty = S.withFolders()

        empty.items = empty.folders.map(CatalogItem.folder)
        empty.sessions = []
        empty.revision = 4
        workspacesReduce(state: &emptyMac, action: .catalog(.told(L.mac, .snapshot(empty))))

        #expect(try #require(state.sidebarSections.first).workspaces.isEmpty)
        #expect(try #require(state.sidebarSections.first).takesDroppedWorkspaces)
        #expect(try #require(S.foldersWindow().sidebarSections.first).takesDroppedWorkspaces == false)
        #expect(L.section(S.foldersOnBoth())?.takesDroppedWorkspaces == false)
        #expect(L.section(emptyMac)?.folders.count == 2)
        #expect(L.section(emptyMac)?.workspaces.isEmpty == true)
        #expect(L.section(emptyMac)?.takesDroppedWorkspaces == false)
        #expect(try #require(WorkspacesState.sample(ids: [1, 2], selection: 1).sidebarSections.first).takesDroppedWorkspaces == false)

        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(try #require(state.sidebarSections.first).takesDroppedWorkspaces == false)
    }

    @Test func aWorkspaceDroppedOnTheHeaderOfAGroupWithNoLooseOneIsLoose() throws {
        var state = Self.noLooseWindow()
        let play = try #require(state.workspaces.first { $0.name == "Play" })
        let effects = workspacesReduce(state: &state, action: .machine(.thisMac, .workspacesDropped([play.id])))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 0)])
        #expect(state.sidebarSections.first?.workspaces.map(\.id) == [play.id])
    }

    /// Whatever the view enables, the header's case takes a workspace in a folder of the
    /// group as the last loose one.
    @Test func aWorkspaceInAFolderDroppedOnTheHeaderIsTheLastLooseOne() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .machine(.thisMac, .workspacesDropped([3])))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 2)])
        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.workspaces[id: 3]?.folder == nil)
    }

    /// A loose workspace dropped on its own header stays where it is.
    @Test func aLooseWorkspaceDroppedOnItsHeaderStays() {
        var state = S.foldersWindow()

        expect(.machine(.thisMac, .workspacesDropped([1])), on: &state)
        expect(.machine(.thisMac, .workspacesDropped([2, 1])), on: &state)
    }

    @Test func aDropOnAMachinesHeaderIsAskedOfItsAgentAlone() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .machine(.machine(L.work.id), .workspacesDropped([7])))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 2)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
    }

    @Test func anotherMachinesHeaderTakesNoWorkspace() {
        var state = S.foldersOnBoth()

        expect(.machine(.machine(L.work.id), .workspacesDropped([3])), on: &state)
        expect(.machine(.thisMac, .workspacesDropped([7])), on: &state)
    }

    @Test func theHeaderMovesNothingWhileTheAgentDoesNotAnswer() {
        var state = Self.noLooseWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        expect(.machine(.thisMac, .workspacesDropped([1])), on: &state)
    }

    /// The old view's This Mac has no folders: its header takes nothing, and its own
    /// workspaces stay where they are.
    @Test func theOldViewsHeaderMovesNothing() {
        var state = WorkspacesState.sample(ids: [1, 2, 3], selection: 1)

        expect(.machine(.thisMac, .workspacesDropped([1])), on: &state)
        expect(.machine(.thisMac, .workspacesDropped([2, 3])), on: &state)
    }

    // MARK: Nothing dragged

    @Test func aDropOfNothingMovesNothing() {
        var state = S.foldersWindow()

        expect(.folder(S.infra, .workspacesDropped([])), on: &state)
        expect(.folder(S.emptyFolder, .workspacesDropped([])), on: &state)
        expect(.machine(.thisMac, .workspacesDropped([])), on: &state)
        expect(.moveWorkspaces([], before: nil, in: Self.infraRows), on: &state)
    }

    // MARK: Selection and collapse

    /// The selected workspace keeps its id, its selection and its tabs: nothing but the
    /// ask and the mirror comes of it, and no terminal is given the keyboard.
    @Test func theSelectedWorkspaceDraggedIntoAFolderStaysSelected() {
        var state = S.foldersWindow()
        let before = state.workspaces[id: 1]
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([1], before: 4, in: Self.infraRows))

        #expect(S.sent(effects) == [.move(id: 2, workspace: CatalogSamples.workspaceID, into: S.infraID, to: 1)])
        #expect(!effects.contains { if case .tabs = $0 { true } else { false } })
        #expect(state.selection == 1)
        #expect(state.workspaces[id: 1]?.tabs == before?.tabs)
        #expect(state.workspaces[id: 1]?.selectedTab == before?.selectedTab)
        #expect(state.workspaces[id: 1]?.catalog == before?.catalog)
    }

    @Test func theSelectedWorkspaceDroppedOnACollapsedFoldersRowExpandsIt() {
        var state = S.foldersWindow()

        state.collapsedFolders = [S.infra, S.emptyFolder]
        workspacesReduce(state: &state, action: .folder(S.infra, .workspacesDropped([1])))

        #expect(state.selectedWorkspace?.folder == S.infraID)
        #expect(state.collapsedFolders == [S.emptyFolder])
    }

    /// The action leaves the folder collapsed for another workspace, and the folder's
    /// dot and count take it in. On screen the list opens it as the drop lands, through
    /// `isExpanded`'s binding, which is macOS's own and kept (J-37).
    @Test func anotherWorkspaceDroppedOnACollapsedFoldersRowLeavesItCollapsed() throws {
        var state = S.foldersWindow()

        if let tab = state.workspaces[id: 2]?.tabs.first?.id {
            state.workspaces[id: 2]?.tabs[id: tab]?.status = .claudeCode(.blocked)
        }

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .folder(S.infra, .workspacesDropped([2])))

        let infra = try #require(state.sidebarSections.first?.folders.first)

        #expect(state.collapsedFolders == [S.infra])
        #expect(infra.workspaces.map(\.id) == [3, 4, 2])
        #expect(infra.signal == .needsInput)
        #expect(infra.needsInputCount == 1)
        #expect(state.selection == 1)
    }

    // MARK: The list and the order

    /// The set of folders is the same, so the list is not made anew, and a rename
    /// popover that is up stays counted.
    @Test func aDragAcrossFoldersKeepsTheList() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .workspace(1, .renameBegan))

        let list = state.sidebarListID
        let popovers = state.renamePopovers

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: 4, in: Self.infraRows))
        workspacesReduce(state: &state, action: .folder(S.emptyFolder, .workspacesDropped([3])))

        #expect(state.sidebarListID == list)
        #expect(state.renamePopovers == popovers)
    }

    /// The window's order is the sidebar's after a drag, so Next Workspace follows it.
    @Test func nextWorkspaceFollowsTheSidebarAfterADrag() throws {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil, in: Self.infraRows))

        let section = try #require(state.sidebarSections.first)

        #expect(state.workspaces.map(\.id) == section.workspaces.map(\.id) + section.folders.flatMap { $0.workspaces.map(\.id) })

        workspacesReduce(state: &state, action: .selectNextWorkspace)

        #expect(state.selection == 3)
    }
}
