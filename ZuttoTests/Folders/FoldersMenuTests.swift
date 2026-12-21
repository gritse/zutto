//
//  FoldersMenuTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A folder's own menu: New Workspace in Folder, in the directory the header's New
/// Workspace takes, selected and in sight; Rename…, its popover counted while it is up
/// and forgotten off screen, a name cut and trimmed and one of nothing not asked;
/// Delete Folder, asking nothing first, its workspaces loose at the end. And New
/// Folder… on the plain sidebar's empty space. On this Mac and on a Mac in the list.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1, selected), Lab (2),
/// and Infra with Play (3) and Build (4), and the empty folder Empty.
struct FoldersMenuTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static let front = WorkspacesEffect.tabs(.focusTerminal(WorkspaceTab.ID(workspace: 1, number: 1)))
    private static let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)

    /// The window with Work's selected tab in a directory, as the agent told it.
    private static func inTmp(_ state: WorkspacesState = S.foldersWindow()) -> WorkspacesState {
        var state = state

        if let tab = state.workspaces[id: 1]?.selectedTab {
            state.workspaces[id: 1]?.tabs[id: tab]?.directory = "/tmp"
        }

        return state
    }

    // MARK: New Workspace in Folder

    @Test func newWorkspaceInFolderIsTheFoldersLastSelectedInTheSelectedTabsDirectory() {
        var state = Self.inTmp()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .newWorkspace))
        let sent = S.sent(effects)

        #expect(sent.map(\.ask) == [CatalogRequest.createWord, CatalogRequest.createWord])
        #expect(sent.first?.folder == S.infraID)
        #expect(sent.first?.session == nil)
        #expect(sent.last?.workspace == sent.first?.workspace)
        #expect(sent.last?.directory == "/tmp")
        #expect(state.selectedWorkspace?.folder == S.infraID)
        #expect(state.sidebarSections.first?.folders.first?.workspaces.last?.id == state.selection)
    }

    @Test func withoutTheSettingItStartsAtHome() {
        var state = Self.inTmp()

        state.config = Config(values: ["workspace-inherit-working-directory": ["false"]])

        let sent = S.sent(workspacesReduce(state: &state, action: .folder(S.infra, .newWorkspace)))

        #expect(sent.count == 2)
        #expect(sent.last?.directory == nil)
    }

    /// A collapsed folder expands around the new workspace, which is selected.
    @Test func newWorkspaceInACollapsedFolderExpandsIt() {
        var state = Self.inTmp()

        state.collapsedFolders = [S.infra]
        workspacesReduce(state: &state, action: .folder(S.infra, .newWorkspace))

        #expect(state.selectedWorkspace?.folder == S.infraID)
        #expect(state.collapsedFolders.isEmpty)
    }

    @Test func newWorkspaceInAFolderOfAMacIsAskedOfItsAgentInItsDirectory() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .selectWorkspace(5))

        if let tab = state.workspaces[id: 5]?.selectedTab {
            state.workspaces[id: 5]?.tabs[id: tab]?.directory = "/srv"
        }

        let effects = workspacesReduce(state: &state, action: .folder(Self.macInfra, .newWorkspace))
        let sent = S.sent(effects, to: L.mac)

        #expect(sent.count == 2)
        #expect(sent.first?.folder == S.infraID)
        #expect(sent.last?.directory == "/srv")
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.selectedWorkspace?.machine == L.work.id)
        #expect(state.selectedWorkspace?.folder == S.infraID)
    }

    /// The directory is the Mac's own tab's, never that of This Mac's selected tab.
    @Test func newWorkspaceInAMacsFolderTakesADirectoryOfThatMac() {
        var state = Self.inTmp(S.foldersOnBoth())

        for id in [Workspace.ID](5...8) {
            if let tab = state.workspaces[id: id]?.selectedTab {
                state.workspaces[id: id]?.tabs[id: tab]?.directory = "/srv"
            }
        }

        #expect(state.selection == 1)

        let sent = S.sent(workspacesReduce(state: &state, action: .folder(Self.macInfra, .newWorkspace)), to: L.mac)

        #expect(sent.count == 2)
        #expect(sent.last?.directory == "/srv")
    }

    /// Each folder is enabled by its own machine: This Mac's not while its agent does
    /// not answer, the Mac's all the same.
    @Test func eachSectionsFoldersAreEnabledByTheirMachine() throws {
        var state = S.foldersOnBoth()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let sections = state.sidebarSections
        let thisMac = try #require(sections.first)
        let mac = try #require(sections.last)

        #expect(thisMac.folders.map(\.canChange) == [false, false])
        #expect(thisMac.folders.map(\.takesNewWorkspaces) == [false, false])
        #expect(mac.folders.map(\.canChange) == [true, true])
        #expect(mac.folders.map(\.takesNewWorkspaces) == [true, true])
    }

    @Test func noWorkspaceIsAskedForWhileTheAgentDoesNotAnswer() throws {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let section = try #require(state.sidebarSections.first)
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .newWorkspace))

        #expect(S.sent(effects).isEmpty)
        #expect(section.folders.map(\.takesNewWorkspaces) == [false, false])
        #expect(section.folders.map(\.canChange) == [false, false])
    }

    // MARK: Rename…

    @Test func renameIsAskedCutAndTrimmed() {
        var state = S.foldersWindow()
        let long = String(repeating: "a", count: 250)
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .rename("  " + long + "  🇵🇱x")))

        #expect(S.sent(effects) == [.rename(id: 2, folder: S.infraID, to: long)])
        #expect(state.folders.first?.name == long)
    }

    @Test(arguments: ["", "   ", "Infra", " Infra "])
    func aNameOfNothingOrTheSameIsNotAsked(name: String) {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .rename(name)))

        #expect(S.sent(effects).isEmpty)
        #expect(state.folders.first?.name == "Infra")
    }

    @Test func renameOnAMacIsAskedOfItsAgent() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .folder(Self.macInfra, .rename("Ops")))

        #expect(S.sent(effects, to: L.mac) == [.rename(id: 2, folder: S.infraID, to: "Ops")])
        #expect(state.folders.map(\.name) == ["Infra", "Empty", "Ops", "Empty"])
    }

    /// The popover counts while it is up, which keeps the pointer from taking the
    /// keyboard, and gives the keyboard back when it goes.
    @Test func theRenamePopoverIsCountedWhileItIsUp() {
        var state = S.foldersWindow()

        expect(.folder(S.infra, .renameBegan), on: &state) {
            $0.renamePopovers = [.folder(S.infra): 1]
        }
        #expect(state.isRenaming)

        expect(.folder(S.infra, .renameEnded), on: &state, effects: [Self.front]) {
            $0.renamePopovers = [:]
        }
    }

    /// One whose folder went, by another Zutto, is forgotten, as SwiftUI may not say
    /// that it went with its row.
    @Test func theRenamePopoverOfAFolderThatWentIsForgotten() {
        var state = S.foldersWindow()
        var deleted = S.withFolders()

        workspacesReduce(state: &state, action: .folder(S.infra, .renameBegan))
        _ = deleted.apply(.close(id: 1, folder: S.infraID), socketFolder: "")
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(deleted))))

        #expect(state.renamePopovers.isEmpty)
        #expect(!state.isRenaming)
    }

    /// A Mac's folder's popover is forgotten once the Mac is switched off; the list
    /// is made anew without its folders, so This Mac's goes too, and the keyboard goes
    /// back to the terminal.
    @Test func theRenamePopoverOfAMachineOutOfSightIsForgotten() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .folder(Self.macInfra, .renameBegan))
        workspacesReduce(state: &state, action: .folder(S.infra, .renameBegan))

        let effects = workspacesReduce(state: &state, action: .remotes(.loaded(RemoteMachineList(machines: [.sampleMac(isEnabled: false)]))))

        #expect(state.renamePopovers.isEmpty)
        #expect(effects.contains(Self.front))
    }

    /// A folder that comes, by another Zutto, makes the list anew: the popovers of its
    /// rows, a folder's and a workspace's, are forgotten and the keyboard goes back,
    /// while a tab's in the strip stays.
    @Test func aFolderThatComesForgetsThePopoversOfTheList() {
        var state = S.foldersWindow()
        var catalog = S.withFolders()

        workspacesReduce(state: &state, action: .folder(S.infra, .renameBegan))
        workspacesReduce(state: &state, action: .workspace(2, .renameBegan))
        workspacesReduce(state: &state, action: .tabs(.tab(WorkspaceTab.ID(workspace: 1, number: 1), .renameBegan), in: 1))
        catalog.folders.append(CatalogFolder(id: "7E0F1A2B-3C4D-4E5F-8A6B-000000000001", name: "New"))
        catalog.revision += 1

        let effects = workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(catalog))))

        #expect(state.renamePopovers == [.tab(WorkspaceTab.ID(workspace: 1, number: 1)): 1])
        #expect(effects.filter { $0 == Self.front }.count == 1)
    }

    /// A folder's popover that says it went after its folder did gives the keyboard
    /// back all the same.
    @Test func theRenameEndOfAFolderThatWentGivesTheKeyboardBack() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .folder(S.infra, .delete(.menu)))

        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .renameEnded))

        #expect(effects == [Self.front])
        #expect(state.renamePopovers.isEmpty)
    }

    /// While the Mac is in sight, its folder's popover counts.
    @Test func theRenamePopoverOfAMachineInSightCounts() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .folder(Self.macInfra, .renameBegan))
        workspacesReduce(state: &state, action: .selectWorkspace(1))

        #expect(state.renamePopovers == [.folder(Self.macInfra): 1])
        #expect(state.isRenaming)
    }

    // MARK: Delete Folder

    /// Deleted, its workspaces are the last of the loose ones in their order, nothing
    /// is asked first, its collapsed id is forgotten, and the keyboard goes back.
    @Test func deleteLeavesItsWorkspacesLooseAtTheEnd() {
        var state = S.foldersWindow()

        state.collapsedFolders = [S.infra]

        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .delete(.menu)))

        #expect(S.sent(effects) == [.close(id: 2, folder: S.infraID)])
        #expect(state.folders.map(\.id) == [S.emptyFolder])
        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.workspaces.map(\.folder) == [nil, nil, nil, nil])
        #expect(state.collapsedFolders.isEmpty)
        #expect(state.closing.confirmation == nil)
        #expect(effects.contains(Self.front))
    }

    /// The selected workspace in the folder stays selected, the last of the loose ones,
    /// and its terminal gets the keyboard.
    @Test func deleteKeepsTheSelectedWorkspaceInTheFolderSelected() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .selectWorkspace(4))

        let tab = state.selectedWorkspace?.selectedTab
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .delete(.menu)))

        #expect(state.selection == 4)
        #expect(state.workspaces.last?.id == 4)
        #expect(state.selectedWorkspace?.folder == nil)
        #expect(tab != nil)
        #expect(effects.contains(.tabs(.focusTerminal(tab ?? WorkspaceTab.ID(workspace: 0, number: 0)))))
    }

    /// Nothing is asked while the agent does not answer.
    @Test func renameAndDeleteAskNothingWhileTheAgentDoesNotAnswer() {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let renamed = workspacesReduce(state: &state, action: .folder(S.infra, .rename("Ops")))
        let deleted = workspacesReduce(state: &state, action: .folder(S.infra, .delete(.menu)))

        #expect(S.sent(renamed).isEmpty)
        #expect(S.sent(deleted).isEmpty)
        #expect(state.folders.map(\.name) == ["Infra", "Empty"])
    }

    @Test func deleteOnAMacIsAskedOfItsAgentAlone() {
        var state = S.foldersOnBoth()
        let effects = workspacesReduce(state: &state, action: .folder(Self.macInfra, .delete(.menu)))

        #expect(S.sent(effects, to: L.mac) == [.close(id: 2, folder: S.infraID)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.folders.map(\.id) == [S.infra, S.emptyFolder, WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)])
        #expect(state.workspaces[id: 3]?.folder == S.infraID)
        #expect(state.workspaces[id: 7]?.folder == nil)
    }

    // MARK: New Folder… elsewhere

    /// The plain sidebar has no header: its empty space offers New Folder… while This
    /// Mac takes a folder; a grouped one offers it on the headers instead.
    @Test func theEmptySpaceOffersNewFolderInThePlainSidebarAlone() {
        var plain = S.foldersWindow()
        var grouped = S.foldersOnBoth()

        #expect(plain.offersNewFolderInEmptySpace)
        #expect(!grouped.offersNewFolderInEmptySpace)

        plain.catalog.machines[.thisMac]?.phase = .connecting
        grouped.catalog.machines[.thisMac] = nil

        #expect(!plain.offersNewFolderInEmptySpace)
        #expect(!grouped.offersNewFolderInEmptySpace)
    }

    /// One question at a time, whatever asks for a second.
    @Test func aSecondQuestionIsNotPutUp() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .workspace(2, .moveToNewFolderRequested))

        expect(.machine(.thisMac, .newFolderRequested), on: &state)
        expect(.workspace(1, .moveToNewFolderRequested), on: &state)
        #expect(state.newFolderPrompt?.workspace == 2)
    }

    /// At the most folders, a workspace's New Folder… is greyed out, as the header's is.
    @Test func aWorkspacesNewFolderIsGreyedOutAtTheMostFolders() {
        var catalog = S.withFolders()

        catalog.folders += (catalog.folders.count..<CatalogLimits.folders).map { index in
            CatalogFolder(id: String(format: "7E0F1A2B-3C4D-4E5F-8A6B-%012d", index), name: "F\(index)")
        }

        let state = S.mirrored(catalog)

        #expect(state.folderMenus[1]?.takesNewFolder == false)
        #expect(S.foldersWindow().folderMenus[1]?.takesNewFolder == true)
    }
}
