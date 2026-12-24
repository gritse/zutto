//
//  SidebarNodesTests.swift
//  ZuttoTests
//

import Foundation
import SidebarOutline
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The sidebar as its outline is handed it: the groups under their headers, or This Mac's
/// rows at the root without groups, folders with what is in them, and what each row can be
/// done to; and in which groups a drag may land.
struct SidebarNodesTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    @Test func withoutGroupsTheRowsAreAtTheRoot() {
        let nodes = S.foldersWindow().sidebarNodes
        let tree = OutlineTree(nodes)

        #expect(tree.children(of: nil) == [.workspace(1), .workspace(2), .folder(S.infra), .folder(S.emptyFolder)])
        #expect(tree.children(of: .folder(S.infra)) == [.workspace(3), .workspace(4)])
        #expect(nodes.map(\.kind) == [.row, .row, .row, .row])
    }

    @Test func eachGroupIsUnderItsHeader() throws {
        var state = S.foldersOnBoth()

        state.collapsedSections = [.machine(L.work.id)]

        let nodes = state.sidebarNodes
        let tree = OutlineTree(nodes)

        #expect(tree.children(of: nil) == [.section(.thisMac), .section(.machine(L.work.id))])
        #expect(tree.children(of: .section(.thisMac)).count == 4)
        #expect(tree.children(of: .section(.machine(L.work.id))).first == .workspace(5))
        #expect(nodes.map(\.isExpanded) == [true, false])

        for header in nodes {
            #expect(header.kind == .header)
            #expect(header.isExpandable)
            #expect(!header.isSelectable)
            #expect(!header.isDraggable)
        }

        #expect(nodes.map(\.item) == state.sidebarSections.map(SidebarRow.header))
    }

    /// A workspace is selected and dragged; a folder is folded by a click anywhere, never
    /// selected, expandable also with nothing in it, and dragged while its agent answers.
    @Test func whatTheRowsCanBeDoneTo() throws {
        var state = S.foldersWindow()

        state.collapsedFolders = [S.infra]

        let workspace = try #require(state.sidebarNodes.first)
        let folders = state.sidebarNodes.suffix(2)

        #expect(workspace.isSelectable && workspace.isDraggable && !workspace.isExpandable && !workspace.togglesOnClick)
        #expect(folders.map(\.isExpanded) == [false, true])
        #expect(folders.allSatisfy { !$0.isSelectable && $0.isDraggable && $0.isExpandable && $0.togglesOnClick })

        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(state.sidebarNodes.suffix(2).map(\.isDraggable) == [false, false])
    }

    /// A machine in the list whose agent does not answer takes no drop, and This Mac of
    /// the old view, which has no agent, does.
    @Test func whereADragMayLand() {
        var state = S.foldersOnBoth()

        #expect(state.sidebarDropRule.openSections == [.thisMac, .machine(L.work.id)])

        state.catalog.machines[L.mac]?.phase = .connecting

        #expect(state.sidebarDropRule.openSections == [.thisMac])

        state.catalog.machines[.thisMac]?.phase = .connecting

        #expect(state.sidebarDropRule.openSections.isEmpty)
        #expect(WorkspacesState.sample(ids: [1], selection: 1).sidebarDropRule.openSections == [.thisMac])
    }

    /// The old view's workspaces are the window's own, in its order.
    @Test func theOldViewsWorkspacesAreRows() {
        let tree = OutlineTree(WorkspacesState.sample(ids: [2, 1], selection: 1).sidebarNodes)

        #expect(tree.children(of: nil) == [.workspace(2), .workspace(1)])
    }

    // MARK: What a row has

    @Test func aRowIsFoundAtAnyDepth() {
        let nodes = S.foldersWindow().sidebarNodes

        #expect(nodes.row(.workspace(4))?.id == .workspace(4))
        #expect(nodes.row(.folder(S.emptyFolder))?.id == .folder(S.emptyFolder))
        #expect(nodes.row(.workspace(99)) == nil)
    }

    /// A header has a menu while it offers something: This Mac's nothing while its agent is
    /// not reached, a machine's always Reconnect.
    @Test func aHeadersMenu() {
        #expect(SidebarRow.header(SidebarSection(id: .thisMac)).offersMenu)
        #expect(!SidebarRow.header(SidebarSection(id: .thisMac, status: .connecting)).offersMenu)
        #expect(SidebarRow.header(SidebarSection(id: .machine("Work"), status: .connecting)).offersMenu)
        #expect(SidebarRow.item(.folder(.sample())).offersMenu)
    }

    /// Tabs dropped on a workspace's row, as the strip's drag has them on the pasteboard, a
    /// `Codable` value as JSON; and only on the rows that take them.
    @Test @MainActor func droppedTabsMoveToTheWorkspace() throws {
        let store = WorkspacesStore.preview()

        store.appear()
        store.send(.addWorkspace)
        store.send(.selectWorkspace(1))
        store.send(.tabs(.newTab, in: 1))

        let tab = try #require(store.state.workspaces[id: 1]?.tabs.last)
        let count = try #require(store.state.workspaces[id: 2]?.tabs.count)

        #expect(store.takesTabs(on: .workspace(2)))
        #expect(!store.takesTabs(on: .workspace(1)))
        #expect(!store.takesTabs(on: .section(.thisMac)))

        store.dropTabs([try JSONEncoder().encode(DraggedTab(id: tab.id)), Data("not a tab".utf8)], on: .workspace(2))

        #expect(store.state.workspaces[id: 1]?.tabs.contains { $0.id == tab.id } == false)
        #expect(store.state.workspaces[id: 2]?.tabs.count == count + 1)
    }

    // MARK: A place of the outline

    @Test(arguments: [
        (.on(.folder(S.infra)), SidebarPlace(section: .thisMac, folder: S.infraID)),
        (.on(.workspace(1)), nil),
        (.on(.section(.thisMac)), nil),
        (.between(parent: nil, before: .workspace(1)), SidebarPlace(section: .thisMac, before: .workspace(1))),
        (.between(parent: .section(.machine("Work")), before: nil), SidebarPlace(section: .machine("Work"))),
        (
            .between(parent: .folder(WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)), before: .workspace(7)),
            SidebarPlace(section: .machine(L.work.id), folder: S.infraID, before: .workspace(7))
        ),
        (.between(parent: .workspace(1), before: nil), nil),
    ] as [(OutlinePlace<SidebarRowID>, SidebarPlace?)])
    func aPlaceOfTheOutline(place: OutlinePlace<SidebarRowID>, expected: SidebarPlace?) {
        #expect(SidebarPlace(place) == expected)
    }
}
