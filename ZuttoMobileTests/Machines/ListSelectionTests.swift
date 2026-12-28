//
//  ListSelectionTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What a tick in the list ticks: a folder stands for its workspaces.
@MainActor
struct ListSelectionTests {
    private let one = Self.workspace("one")
    private let two = Self.workspace("two")
    private let loose = Self.workspace("loose")
    private let outer = Self.folder("outer")
    private let inner = Self.folder("inner")
    private let empty = Self.folder("empty")

    /// `outer` has `one`, and `inner` in it has `two`.
    private var folders: [ListItem.ID: Set<ListItem.ID>] {
        [outer: [one, two], inner: [two], empty: []]
    }

    @Test func folderTicksEverythingInItAtAnyDepth() {
        var selection = ListSelection()

        selection[in: folders] = [outer]

        #expect(selection.ticked == [outer, inner, one, two])
    }

    @Test func folderThatIsUntickedUnticksEverythingInIt() {
        var selection = ListSelection()

        selection[in: folders] = [outer, loose]
        selection[in: folders].remove(outer)

        #expect(selection.ticked == [loose])
    }

    @Test func workspaceThatIsUntickedLeavesTheOthersTicked() {
        var selection = ListSelection()

        selection[in: folders] = [outer]
        selection[in: folders].remove(one)

        #expect(selection.ticked == [inner, two])
    }

    @Test func folderIsTickedOnceAllOfItsWorkspacesAre() {
        var selection = ListSelection()

        selection[in: folders].insert(one)

        #expect(selection.ticked == [one])

        selection[in: folders].insert(two)

        #expect(selection.ticked == [one, two, inner, outer])
    }

    @Test func emptyFolderHasNothingToTick() {
        var selection = ListSelection()

        selection[in: folders].insert(empty)

        #expect(selection.ticked.isEmpty)
    }

    /// "Select All" once unticked what was in a folder that was ticked before.
    @Test func allOfThemAreTickedWhateverWasTickedBefore() throws {
        let store = ZuttoStore.preview([
            PreviewMachine("Studio", items: [
                .workspace("Shop", tabs: [PreviewTab("zsh")]),
                .folder("Clients", [.workspace("Payments", tabs: [PreviewTab("zsh")])]),
            ]),
        ])

        let items = try #require(store.machines[0].items)
        var selection = ListSelection()

        selection[in: items.folderContents] = [items[1].id]
        #expect(selection.workspaces(on: store.machines).map(\.name) == ["Payments"])
        #expect(!selection.isAll(on: store.machines))

        selection.toggleAll(on: store.machines)
        #expect(selection.workspaces(on: store.machines).map(\.name) == ["Shop", "Payments"])
        #expect(selection.ticked.contains(items[1].id))
        #expect(selection.isAll(on: store.machines))

        selection.toggleAll(on: store.machines)
        #expect(selection.ticked.isEmpty)
    }

    /// A machine that went takes its workspaces out of what is counted and closed, and they are ticked still when it is
    /// back.
    @Test func workspacesOfAMachineThatWentAreNotCounted() async {
        let store = ZuttoStore.preview([
            PreviewMachine("Studio", items: [.workspace("Shop", tabs: [PreviewTab("zsh")])]),
            PreviewMachine("Attic", items: [.workspace("Notes", tabs: [PreviewTab("zsh")])]),
        ])

        var selection = ListSelection()

        selection.toggleAll(on: store.machines)
        #expect(selection.workspaces(on: store.machines).count == 2)

        store.director?.set(.troubled(Trouble(.noAnswer)), of: store.machines[1].id)
        #expect(await eventually { !store.machines[1].takesChanges })
        #expect(store.machines[1].workspaces?.count == 1)
        #expect(selection.workspaces(on: store.machines).map(\.name) == ["Shop"])
        #expect(selection.isAll(on: store.machines))

        store.director?.set(.connected, of: store.machines[1].id)
        #expect(await eventually { store.machines[1].takesChanges })
        #expect(selection.workspaces(on: store.machines).count == 2)
    }

    private static let machine = Machine.ID(rawValue: "A0000000-0000-4000-8000-000000000001")

    private static func workspace(_ id: String) -> ListItem.ID {
        .workspace(Workspace.ID(machine: machine, workspace: id))
    }

    private static func folder(_ id: String) -> ListItem.ID {
        .folder(WorkspaceFolder.ID(machine: machine, folder: id))
    }
}
