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

    private static let machine = Machine.ID(rawValue: "A0000000-0000-4000-8000-000000000001")

    private static func workspace(_ id: String) -> ListItem.ID {
        .workspace(Workspace.ID(machine: machine, workspace: id))
    }

    private static func folder(_ id: String) -> ListItem.ID {
        .folder(WorkspaceFolder.ID(machine: machine, folder: id))
    }
}
