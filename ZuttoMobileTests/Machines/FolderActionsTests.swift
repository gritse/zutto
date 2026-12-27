//
//  FolderActionsTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// Folders made and left from a workspace's menu.
@MainActor
struct FolderActionsTests {
    private static func workspace(_ name: String) -> PreviewItem {
        .workspace(name, tabs: [PreviewTab("zsh")])
    }

    private func store(_ items: [PreviewItem]) -> ZuttoStore {
        ZuttoStore.preview([PreviewMachine("Studio", items: items)])
    }

    @Test func workspaceThatIsTakenOutStandsRightAfterItsFolder() throws {
        let store = store([.folder("Infra", [Self.workspace("DNS"), Self.workspace("Mail")]), Self.workspace("Shop")])
        let folder = try store.folder(called: "Infra")

        store.takeOut(try store.workspace(called: "DNS").id, of: folder.id)

        #expect(store.topLevel == ["Infra", "DNS", "Shop"])
        #expect(folder.items.names == ["Mail"])
    }

    @Test func workspaceOfTheLastFolderGoesToTheEnd() throws {
        let store = store([Self.workspace("Shop"), .folder("Infra", [Self.workspace("DNS")])])

        store.takeOut(try store.workspace(called: "DNS").id, of: try store.folder(called: "Infra").id)

        #expect(store.topLevel == ["Shop", "Infra", "DNS"])
    }

    @Test func workspaceOfAFolderInAFolderStaysInTheOuterOne() throws {
        let store = store([.folder("Infra", [.folder("Old", [Self.workspace("DNS")]), Self.workspace("Mail")])])

        store.takeOut(try store.workspace(called: "DNS").id, of: try store.folder(called: "Old").id)

        #expect(try store.folder(called: "Infra").items.names == ["Old", "DNS", "Mail"])
    }

    @Test(arguments: [("", "New Folder"), ("  \n", "New Folder"), (" Sites ", "Sites")])
    func newFolderIsCalledAsItWasTypedOrByTheUsualName(typed: String, name: String) throws {
        let store = store([Self.workspace("Shop")])
        let machine = try #require(store.machines.first)

        #expect(store.makeFolder(on: machine.id, named: typed) != nil)
        #expect(store.topLevel == ["Shop", name])
    }

    @Test func newFolderIsThereForTheWorkspaceAtOnce() throws {
        let store = store([Self.workspace("Shop")])
        let shop = try store.workspace(called: "Shop")
        let folder = try #require(store.makeFolder(on: shop.id.machine, named: "Sites"))

        store.move([.workspace(shop.id)], before: nil, in: .folder(folder))

        #expect(store.topLevel == ["Sites"])
        #expect(try store.folder(called: "Sites").items.names == ["Shop"])
        #expect(store.failedChanges == nil)
    }
}
