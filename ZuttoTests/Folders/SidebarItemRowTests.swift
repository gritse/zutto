//
//  SidebarItemRowTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Which rows of the sidebar are drawn again: those that show something else.
struct SidebarItemRowTests {
    private static func isSame(_ first: SidebarRow, _ second: SidebarRow) -> Bool {
        SidebarItemRow(row: first, workspaceTitle: .tab, rename: {}, send: { _ in })
            == SidebarItemRow(row: second, workspaceTitle: .tab, rename: {}, send: { _ in })
    }

    @Test func aRowThatShowsTheSameIsLeftAlone() {
        #expect(Self.isSame(.item(.workspace(.sample(id: 1, showing: [.idle]))), .item(.workspace(.sample(id: 1, showing: [.idle])))))
        #expect(Self.isSame(.item(.folder(.sample())), .item(.folder(.sample()))))
        #expect(Self.isSame(.header(SidebarSection(id: .thisMac)), .header(SidebarSection(id: .thisMac))))
    }

    /// Everything `WorkspaceRow` draws: the name and what it follows, the icon, its color,
    /// the dot and the count.
    @Test(arguments: [
        { $0.name = "Name" },
        { $0.icon = WorkspaceIconChoice(symbol: "star") },
        { $0.color = WorkspaceColor.allCases.last },
        { $0.tabs[0].name = "Tab" },
        { $0.tabs[0].title = "Title" },
        { $0.tabs[0].directory = "/tmp" },
        { $0.tabs[0].status = nil },
        { $0.tabs[0].outcomeWasSeen.toggle() },
        { $0.tabs.append(.sample(id: $0.tabs[0].id, showing: .needsInput)) },
        { $0.tabs = [] },
    ] as [@Sendable (inout Workspace) -> Void])
    func aWorkspaceThatChangedIsDrawnAgain(change: @Sendable (inout Workspace) -> Void) {
        let before = Workspace.sample(id: 1, showing: [.finished])
        var after = before

        change(&after)

        #expect(!Self.isSame(.item(.workspace(before)), .item(.workspace(after))))
        // A collapsed folder shows what is in it.
        #expect(!Self.isSame(.item(.folder(Self.folder([.workspace(before)]))), .item(.folder(Self.folder([.workspace(after)])))))
    }

    private static func folder(_ items: [SidebarItem], isExpanded: Bool = false) -> SidebarFolder {
        SidebarFolder(id: SidebarFolder.sample().id, name: "Folder", items: items, isExpanded: isExpanded)
    }

    @Test func aFolderThatIsRenamedOrExpandedIsDrawnAgain() {
        var renamed = Self.folder([])

        renamed = SidebarFolder(id: renamed.id, name: "Other", items: [], isExpanded: false)

        #expect(!Self.isSame(.item(.folder(Self.folder([]))), .item(.folder(renamed))))
        #expect(!Self.isSame(.item(.folder(Self.folder([]))), .item(.folder(Self.folder([], isExpanded: true)))))
    }

    @Test func aHeaderWhoseMachineStandsOtherwiseIsDrawnAgain() {
        let ready = SidebarSection(id: .machine("Work"))
        var ends = ready

        ends.endsAtLogout = true

        #expect(!Self.isSame(.header(ready), .header(SidebarSection(id: .machine("Work"), status: .connecting))))
        #expect(!Self.isSame(.header(ready), .header(ends)))
    }

    @Test func whatWorkspacesAreCalledAfterCounts() {
        let row = SidebarRow.item(.workspace(.sample(id: 1, showing: [.idle])))
        let byTab = SidebarItemRow(row: row, workspaceTitle: .tab, rename: {}, send: { _ in })
        let byDirectory = SidebarItemRow(row: row, workspaceTitle: .directory, rename: {}, send: { _ in })

        #expect(byTab != byDirectory)
    }
}
