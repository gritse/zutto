//
//  FoldersNestedTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A folder in another folder, which a later Zutto may make: shown as it is, and
/// everything that walks the folders goes into it.
///
/// The window (`nested()`): Work (1, selected), Infra with Play (2), the folder DNS with
/// Build (3), and Notes, the empty folder, and Lab (4) below Infra.
struct FoldersNestedTests {
    private typealias S = CatalogWindowSamples

    private static let dnsID = "7E0F1A2B-3C4D-4E5F-8A6B-000000000004"
    private static let dns = WorkspaceFolder.ID(machine: .thisMac, folder: dnsID)
    private static let notes = S.emptyFolder

    private static func nested() -> WorkspacesState {
        var catalog = S.withFolders()

        catalog.items = [
            .workspace(CatalogSamples.workspace),
            .folder(CatalogFolder(id: S.infraID, name: "Infra")),
            .workspace(CatalogWorkspace(id: S.otherWorkspaceID, number: 4, name: "Play", folder: S.infraID)),
            .folder(CatalogFolder(id: dnsID, name: "DNS", folder: S.infraID)),
            .workspace(CatalogWorkspace(id: S.buildID, number: 5, name: "Build", folder: dnsID)),
            .folder(CatalogFolder(id: S.emptyFolderID, name: "Notes", folder: S.infraID)),
            .workspace(CatalogWorkspace(id: S.labID, number: 6, name: "Lab")),
        ]

        var state = S.mirrored(catalog)

        workspacesReduce(state: &state, action: .selectWorkspace(1))

        return state
    }

    @Test func itIsShownWhereItIs() {
        let state = Self.nested()

        #expect(state.sidebarOutline == "Work Infra(Play DNS(Build) Notes()) Lab")
        #expect(state.workspaces.map(\.name) == ["Work", "Play", "Build", "Lab"])
        #expect(state.folders.map(\.parent) == [nil, S.infraID, S.infraID])
    }

    @Test func nextAndPreviousGoThroughItAsShown() {
        var state = Self.nested()
        var visited: [String?] = []

        for action in [WorkspacesAction.selectNextWorkspace, .selectNextWorkspace, .selectNextWorkspace, .selectPreviousWorkspace] {
            workspacesReduce(state: &state, action: action)
            visited.append(state.selectedWorkspace?.name)
        }

        #expect(visited == ["Play", "Build", "Lab", "Build"])
    }

    /// The dot and the count of a collapsed folder are of all workspaces in it, at any
    /// depth; an expanded one leaves them to what is in it.
    @Test func aCollapsedFolderSumsUpAllInIt() throws {
        var state = Self.nested()

        for id in [2, 3] {
            let tab = try #require(state.workspaces[id: id]?.tabs.first?.id)

            state.workspaces[id: id]?.tabs[id: tab]?.status = .claudeCode(id == 2 ? .working : .blocked)
        }

        state.collapsedFolders = [S.infra, Self.dns]

        let folders = try #require(state.sidebarSections.first).folders

        #expect(folders.map(\.name) == ["Infra", "DNS", "Notes"])
        #expect(folders.map(\.signal) == [.needsInput, .needsInput, nil])
        #expect(folders.map(\.needsInputCount) == [1, 1, nil])
        #expect(folders[0].everyWorkspace.map(\.name) == ["Play", "Build"])

        state.collapsedFolders = [Self.dns]

        #expect(try #require(state.sidebarSections.first).folders.map(\.needsInputCount) == [nil, 1, nil])
    }

    @Test func aWorkspaceSelectedInItExpandsEveryFolderAboveIt() {
        var state = Self.nested()

        state.collapsedFolders = [S.infra, Self.dns, Self.notes]
        workspacesReduce(state: &state, action: .selectWorkspace(3))

        #expect(state.collapsedFolders == [Self.notes])
    }

    /// The person collapses the outer folder around the selected workspace: it stays so,
    /// and the inner one is left as it was.
    @Test func aFolderCollapsedAroundTheSelectionStaysCollapsed() {
        var state = Self.nested()

        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .folder(S.infra, .setExpanded(false)))
        workspacesReduce(state: &state, action: .folder(Self.dns, .moveUp(.menu)))

        #expect(state.collapsedFolders == [S.infra])
    }

    /// Another Zutto puts the folder with the selected workspace into a collapsed one: that
    /// one expands, and the folder the person collapsed themselves does not.
    @Test func aFolderMovedIntoACollapsedOneAroundTheSelectionExpandsThatOne() throws {
        var state = Self.nested()

        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .folder(Self.dns, .setExpanded(false)))
        state.collapsedFolders.insert(Self.notes)

        var moved = try #require(state.catalog.machines[.thisMac]?.view)

        _ = moved.apply(.move(id: 1, folder: Self.dnsID, into: S.emptyFolderID, to: 0), socketFolder: "")
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(moved))))

        #expect(state.sidebarOutline == "Work Infra(Play Notes(DNS(Build))) Lab")
        #expect(state.collapsedFolders == [Self.dns])
    }

    /// Every folder by its name, in the order shown, but the workspace's own.
    @Test func moveToFolderListsThemAll() {
        let menus = Self.nested().folderMenus

        #expect(menus[1]?.folders.map(\.name) == ["Infra", "DNS", "Notes"])
        #expect(menus[3]?.folders.map(\.name) == ["Infra", "Notes"])
    }

    @Test func aWorkspaceIsMovedIntoItAsItsLast() {
        var state = Self.nested()
        let effects = workspacesReduce(state: &state, action: .workspace(1, .moveToFolder(Self.dnsID)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: CatalogSamples.workspaceID, into: Self.dnsID, to: 1)])
        #expect(state.sidebarOutline == "Infra(Play DNS(Build Work) Notes()) Lab")
    }

    /// ⌘N in a workspace of it asks for one in it, not in the folder it is in.
    @Test func newWorkspaceFromAWorkspaceInItIsItsLast() {
        var state = Self.nested()

        workspacesReduce(state: &state, action: .selectWorkspace(3))

        let sent = S.sent(workspacesReduce(state: &state, action: .addWorkspace))

        #expect(sent.count == 2)
        #expect(sent.first?.folder == Self.dnsID)
        #expect(state.selectedWorkspace?.catalog?.workspace == sent.first?.workspace)
        #expect(state.selectedWorkspace?.folder == Self.dnsID)
        #expect(state.sidebarOutline == "Work Infra(Play DNS(Build ?) Notes()) Lab")
    }

    /// Among what is in its own folder, and not out of it.
    @Test func moveUpAndDownStayInItsFolder() throws {
        var state = Self.nested()
        let folders = try #require(state.sidebarSections.first).folders

        #expect(folders.map(\.canMoveUp) == [true, true, true])
        #expect(folders.map(\.canMoveDown) == [true, true, false])

        let effects = workspacesReduce(state: &state, action: .folder(Self.dns, .moveUp(.menu)))

        #expect(S.sent(effects) == [.move(id: 2, folder: Self.dnsID, into: S.infraID, to: 0)])
        #expect(state.sidebarOutline == "Work Infra(DNS(Build) Play Notes()) Lab")
        #expect(S.sent(workspacesReduce(state: &state, action: .folder(Self.dns, .moveUp(.menu)))).isEmpty)
    }

    /// One level up, right below the folder it was in.
    @Test func removeFromFolderGoesOneLevelUp() {
        var state = Self.nested()
        let effects = workspacesReduce(state: &state, action: .workspace(3, .removeFromFolder))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.buildID, into: S.infraID, to: 2)])
        #expect(state.sidebarOutline == "Work Infra(Play DNS() Build Notes()) Lab")

        workspacesReduce(state: &state, action: .workspace(3, .removeFromFolder))

        #expect(state.sidebarOutline == "Work Infra(Play DNS() Notes()) Build Lab")
    }

    /// What is in a deleted folder takes its place, in the folder that one was in.
    @Test func deleteFolderLeavesWhatIsInItInItsParent() {
        var inner = Self.nested()
        var outer = Self.nested()

        workspacesReduce(state: &inner, action: .folder(Self.dns, .delete))
        workspacesReduce(state: &outer, action: .folder(S.infra, .delete))

        #expect(inner.sidebarOutline == "Work Infra(Play Build Notes()) Lab")
        #expect(outer.sidebarOutline == "Work Play DNS(Build) Notes() Lab")
    }

    /// Dragged, it comes out to the top level, which is all the rule offers a folder
    /// (`SidebarDropRuleTests`).
    @Test func aDragTakesItOutToTheTopLevel() {
        var state = Self.nested()
        let effects = workspacesReduce(state: &state, action: .dropFolder(Self.dns, before: .workspace(4)))

        #expect(S.sent(effects) == [.move(id: 2, folder: Self.dnsID, into: nil, to: 2)])
        #expect(state.sidebarOutline == "Work Infra(Play Notes()) DNS(Build) Lab")
    }
}
