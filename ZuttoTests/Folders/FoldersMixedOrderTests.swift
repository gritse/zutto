//
//  FoldersMixedOrderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A catalog whose workspaces and folders are mixed, as another client may leave it, in a
/// list that shows the workspaces first: what the person moves lands where they see it,
/// by a place among both kinds, and nothing is asked that they would not see.
///
/// The window (`mixed()`): the catalog's top level is Work, Infra, Lab, Empty, and Infra
/// has Play and Build, so that the sidebar lists Work (1), Lab (2), Infra with Play (3)
/// and Build (4), and Empty.
struct FoldersMixedOrderTests {
    private typealias S = CatalogWindowSamples

    private static let loose = SidebarRowsID(section: .thisMac, folder: nil)

    private static func mixed() -> WorkspacesState {
        let catalog = S.withFolders()

        return S.mirrored(
            Catalog(
                id: catalog.id,
                revision: catalog.revision,
                workspaces: catalog.workspaces,
                sessions: catalog.sessions,
                folders: catalog.folders,
                order: [CatalogSamples.workspaceID, S.infraID, S.labID, S.emptyFolderID, S.otherWorkspaceID, S.buildID]
            )
        )
    }

    /// The list's order, the loose workspaces and then the folders, each with its own.
    private static func listed(_ state: WorkspacesState) -> [String] {
        let section = state.sidebarSections.first
        let loose = section?.workspaces.map { $0.name ?? "" } ?? []

        return loose + (section?.folders.map { folder in
            ([folder.name] + folder.workspaces.map { $0.name ?? "" }).joined(separator: " ")
        } ?? [])
    }

    @Test func theListShowsTheWorkspacesFirst() {
        #expect(Self.listed(Self.mixed()) == ["Work", "Lab", "Infra Play Build", "Empty"])
    }

    /// Down past a folder that is between them, which the list does not show there.
    @Test func aWorkspaceDroppedLastGoesAfterTheLastWorkspace() {
        var state = Self.mixed()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([1], before: nil, in: Self.loose))

        #expect(S.sent(effects) == [.move(id: 2, workspace: CatalogSamples.workspaceID, to: 2)])
        #expect(Self.listed(state) == ["Lab", "Work", "Infra Play Build", "Empty"])
    }

    @Test func aWorkspaceDroppedBeforeAnotherTakesItsPlaceAmongBoth() {
        var state = Self.mixed()
        let effects = workspacesReduce(state: &state, action: .moveWorkspaces([4], before: 2, in: Self.loose))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.buildID, into: nil, to: 2)])
        #expect(Self.listed(state) == ["Work", "Build", "Lab", "Infra Play", "Empty"])
    }

    /// Where they are in the list already: the folders between are not seen, and stay.
    @Test func whatTheListWouldShowTheSameIsNotAsked() {
        var state = Self.mixed()

        for (moved, target) in [([1], 2), ([2], nil), ([1, 2], nil)] as [([Workspace.ID], Workspace.ID?)] {
            #expect(S.sent(workspacesReduce(state: &state, action: .moveWorkspaces(moved, before: target, in: Self.loose))).isEmpty)
        }

        #expect(S.sent(workspacesReduce(state: &state, action: .folder(S.infra, .dropped(before: S.emptyFolder)))).isEmpty)
        #expect(S.sent(workspacesReduce(state: &state, action: .folder(S.emptyFolder, .dropped(before: nil)))).isEmpty)
        #expect(Self.listed(state) == ["Work", "Lab", "Infra Play Build", "Empty"])
    }

    @Test func aFolderMovesPastTheNextFolder() {
        var down = Self.mixed()
        var up = Self.mixed()
        let fromDown = workspacesReduce(state: &down, action: .folder(S.infra, .moveDown(.menu)))
        let fromUp = workspacesReduce(state: &up, action: .folder(S.emptyFolder, .moveUp(.menu)))

        #expect(S.sent(fromDown) == [.move(id: 2, folder: S.infraID, to: 3)])
        #expect(S.sent(fromUp) == [.move(id: 2, folder: S.emptyFolderID, to: 1)])
        #expect(Self.listed(down) == ["Work", "Lab", "Empty", "Infra Play Build"])
        #expect(Self.listed(up) == Self.listed(down))
    }

    /// The deleted folder's workspaces are where it was, before Lab.
    @Test func aDeletedFoldersWorkspacesAreLooseWhereItWas() {
        var state = Self.mixed()

        workspacesReduce(state: &state, action: .folder(S.infra, .delete))

        #expect(Self.listed(state) == ["Work", "Play", "Build", "Lab", "Empty"])
    }

    /// A folder in another is listed beside it for now, with its workspaces, so that
    /// nothing is out of sight.
    @Test func aFolderInAnotherIsListed() {
        var state = Self.mixed()
        let moved = CatalogEvent.folder(
            CatalogEvent.folderMovedWord,
            CatalogFolder(id: S.infraID, name: "Infra", folder: S.emptyFolderID),
            at: 0,
            revision: 4
        )

        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, moved)))

        #expect(Self.listed(state) == ["Work", "Lab", "Empty", "Infra Play Build"])
    }
}
