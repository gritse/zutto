//
//  FoldersReorderTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A folder moved among its group's folders: dropped before another or after the last,
/// or one place up or down by its menu, asked as one `move` by its place among the
/// other folders. Nothing is asked where it stands already, at the ends, for a folder
/// that is gone, across machines or while the agent does not answer. The selection,
/// the collapsed folders and the list stay.
///
/// The window (`threeFolders()`): Work (1, selected), Lab (2), and Infra with Play (3)
/// and Build (4), the empty folder Empty, and the empty folder Spare, in that order.
struct FoldersReorderTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static let spareID = "7E0F1A2B-3C4D-4E5F-8A6B-000000000003"
    private static let spare = WorkspaceFolder.ID(machine: .thisMac, folder: spareID)
    private static let front = WorkspacesEffect.tabs(.focusTerminal(WorkspaceTab.ID(workspace: 1, number: 1)))

    /// `foldersWindow()` with a third folder, Spare, after Empty.
    private static func threeFolders() -> WorkspacesState {
        var catalog = S.withFolders()

        catalog.folders.append(CatalogFolder(id: spareID, name: "Spare"))

        var state = S.mirrored(catalog)

        workspacesReduce(state: &state, action: .selectWorkspace(1))

        return state
    }

    private static func names(_ state: WorkspacesState) -> [String] {
        state.folders.map(\.name)
    }

    // MARK: Dropped

    @Test func aFolderDroppedFirstIsAskedToTheFirstPlace() {
        var state = Self.threeFolders()
        let effects = workspacesReduce(state: &state, action: .folder(Self.spare, .dropped(before: S.infra)))

        #expect(S.sent(effects) == [.move(id: 2, folder: Self.spareID, to: 0)])
        #expect(Self.names(state) == ["Spare", "Infra", "Empty"])
    }

    @Test func aFolderDroppedLastIsAskedToTheLastPlace() {
        var state = Self.threeFolders()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .dropped(before: nil)))

        #expect(S.sent(effects) == [.move(id: 2, folder: S.infraID, to: 2)])
        #expect(Self.names(state) == ["Empty", "Spare", "Infra"])
    }

    /// Down: the place is among the others, the folder taken out first.
    @Test func aFolderDroppedFurtherDownIsAskedByItsPlaceAmongTheOthers() {
        var state = Self.threeFolders()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .dropped(before: Self.spare)))

        #expect(S.sent(effects) == [.move(id: 2, folder: S.infraID, to: 1)])
        #expect(Self.names(state) == ["Empty", "Infra", "Spare"])
    }

    @Test func aFolderDroppedFurtherUpIsAskedByItsPlaceAmongTheOthers() {
        var state = Self.threeFolders()
        let effects = workspacesReduce(state: &state, action: .folder(Self.spare, .dropped(before: S.emptyFolder)))

        #expect(S.sent(effects) == [.move(id: 2, folder: Self.spareID, to: 1)])
        #expect(Self.names(state) == ["Infra", "Spare", "Empty"])
    }

    @Test func theMoveIsWrittenAsTheAgentsWordsHaveIt() {
        var state = Self.threeFolders()
        let sent = S.sent(workspacesReduce(state: &state, action: .folder(Self.spare, .dropped(before: S.infra))))

        #expect(sent.map(Self.line) == [#"{"ask":"move","folder":"\#(Self.spareID)","id":2,"index":0}"#])
    }

    private static func line(_ request: CatalogRequest) -> String {
        String(decoding: DaemonLine.encoded(request).dropLast(), as: UTF8.self)
    }

    /// Before the next folder, before itself, or after the last when it is the last:
    /// where it stands already.
    @Test(arguments: [
        (S.infra, S.emptyFolder as WorkspaceFolder.ID?),
        (S.infra, S.infra),
        (S.emptyFolder, FoldersReorderTests.spare),
        (FoldersReorderTests.spare, nil),
        (FoldersReorderTests.spare, FoldersReorderTests.spare),
    ])
    func aFolderDroppedWhereItStandsAsksNothing(folder: WorkspaceFolder.ID, target: WorkspaceFolder.ID?) {
        var state = Self.threeFolders()

        expect(.folder(folder, .dropped(before: target)), on: &state)
    }

    // MARK: Nothing moves

    @Test func nothingMovesWhileTheAgentDoesNotAnswer() throws {
        var state = Self.threeFolders()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let folders = try #require(state.sidebarSections.first).folders

        #expect(folders.map(\.canMoveUp) == [false, false, false])
        #expect(folders.map(\.canMoveDown) == [false, false, false])

        expect(.folder(Self.spare, .dropped(before: S.infra)), on: &state)
        expect(.folder(Self.spare, .moveUp(.menu)), on: &state, effects: [Self.front])
        expect(.folder(S.infra, .moveDown(.menu)), on: &state, effects: [Self.front])
    }

    /// A folder another Zutto deleted, dragged or chosen from its menu before the list
    /// knew, and a drop before one that went.
    @Test func aFolderThatWentMovesNothing() {
        var state = Self.threeFolders()
        var deleted = state.catalog.machines[.thisMac]?.view ?? S.withFolders()

        _ = deleted.apply(.close(id: 1, folder: Self.spareID), socketFolder: "")
        workspacesReduce(state: &state, action: .catalog(.told(.thisMac, .snapshot(deleted))))

        #expect(Self.names(state) == ["Infra", "Empty"])

        expect(.folder(Self.spare, .dropped(before: S.infra)), on: &state)
        expect(.folder(Self.spare, .moveUp(.menu)), on: &state)
        expect(.folder(S.infra, .dropped(before: Self.spare)), on: &state)
    }

    /// The two Macs have the same ids: This Mac's folder before the Mac's, or the other
    /// way round, moves nothing on either.
    @Test func aDropBeforeAnotherMachinesFolderMovesNothing() {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let macEmpty = WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)

        expect(.folder(S.emptyFolder, .dropped(before: macInfra)), on: &state)
        expect(.folder(macEmpty, .dropped(before: S.infra)), on: &state)
    }

    // MARK: On a Mac in the list

    @Test func aMacsFolderIsAskedOfItsAgentAlone() {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let macEmpty = WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)
        let effects = workspacesReduce(state: &state, action: .folder(macEmpty, .dropped(before: macInfra)))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, folder: S.emptyFolderID, to: 0)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.folders.map(\.id) == [S.infra, S.emptyFolder, macEmpty, macInfra])
    }

    @Test func aMacsFolderMovesDownByItsMenuOnItsAgent() {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let macEmpty = WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)
        let effects = workspacesReduce(state: &state, action: .folder(macInfra, .moveDown(.menu)))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, folder: S.infraID, to: 1)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
        #expect(state.folders.map(\.id) == [S.infra, S.emptyFolder, macEmpty, macInfra])
    }

    // MARK: Move Up and Move Down

    @Test func moveUpTakesThePlaceOfTheFolderAbove() {
        var state = Self.threeFolders()
        let effects = workspacesReduce(state: &state, action: .folder(Self.spare, .moveUp(.menu)))

        #expect(S.sent(effects) == [.move(id: 2, folder: Self.spareID, to: 1)])
        #expect(effects.last == Self.front)
        #expect(Self.names(state) == ["Infra", "Spare", "Empty"])
    }

    @Test func moveDownTakesThePlaceOfTheFolderBelow() {
        var state = Self.threeFolders()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .moveDown(.menu)))

        #expect(S.sent(effects) == [.move(id: 2, folder: S.infraID, to: 1)])
        #expect(effects.last == Self.front)
        #expect(Self.names(state) == ["Empty", "Infra", "Spare"])
    }

    /// VoiceOver's Move Up moves the folder as the menu's does, and leaves the keyboard
    /// where it is, so that VoiceOver's cursor stays on the folder.
    @Test func voiceOversMoveUpLeavesTheKeyboard() {
        var menu = Self.threeFolders()
        var voiceOver = Self.threeFolders()
        let fromMenu = workspacesReduce(state: &menu, action: .folder(Self.spare, .moveUp(.menu)))
        let fromVoiceOver = workspacesReduce(state: &voiceOver, action: .folder(Self.spare, .moveUp(.accessibility)))

        #expect(fromMenu.contains(Self.front))
        #expect(!fromVoiceOver.contains(Self.front))
        #expect(S.sent(fromVoiceOver) == S.sent(fromMenu))
        #expect(voiceOver == menu)
        #expect(Self.names(voiceOver) == ["Infra", "Spare", "Empty"])
    }

    /// VoiceOver's Move Down moves the folder as the menu's does, leaving the keyboard.
    @Test func voiceOversMoveDownLeavesTheKeyboard() {
        var menu = Self.threeFolders()
        var voiceOver = Self.threeFolders()
        let fromMenu = workspacesReduce(state: &menu, action: .folder(S.infra, .moveDown(.menu)))
        let fromVoiceOver = workspacesReduce(state: &voiceOver, action: .folder(S.infra, .moveDown(.accessibility)))

        #expect(fromMenu.contains(Self.front))
        #expect(!fromVoiceOver.contains(Self.front))
        #expect(S.sent(fromVoiceOver) == S.sent(fromMenu))
        #expect(voiceOver == menu)
        #expect(Self.names(voiceOver) == ["Empty", "Infra", "Spare"])
    }

    /// VoiceOver's Delete Folder deletes it as the menu's does, leaving the keyboard.
    @Test func voiceOversDeleteLeavesTheKeyboard() {
        var menu = Self.threeFolders()
        var voiceOver = Self.threeFolders()
        let fromMenu = workspacesReduce(state: &menu, action: .folder(Self.spare, .delete(.menu)))
        let fromVoiceOver = workspacesReduce(state: &voiceOver, action: .folder(Self.spare, .delete(.accessibility)))

        #expect(fromMenu.contains(Self.front))
        #expect(!fromVoiceOver.contains(Self.front))
        #expect(S.sent(fromVoiceOver) == S.sent(fromMenu))
        #expect(voiceOver == menu)
    }

    /// The first does not move up and the last not down: greyed out, and asked
    /// nothing should it be sent, the keyboard going back all the same.
    @Test func theEndsDoNotMovePastThemselves() throws {
        var state = Self.threeFolders()
        let folders = try #require(state.sidebarSections.first).folders

        #expect(folders.map(\.canMoveUp) == [false, true, true])
        #expect(folders.map(\.canMoveDown) == [true, true, false])

        expect(.folder(S.infra, .moveUp(.menu)), on: &state, effects: [Self.front])
        expect(.folder(Self.spare, .moveDown(.menu)), on: &state, effects: [Self.front])
    }

    /// One folder alone moves neither way.
    @Test func aFolderAloneMovesNeitherWay() throws {
        var catalog = S.withFolders()

        catalog.folders.removeLast()

        var state = S.mirrored(catalog)
        let folder = try #require(state.sidebarSections.first?.folders.first)

        #expect(!folder.canMoveUp)
        #expect(!folder.canMoveDown)

        for action in [FolderAction.moveUp(.menu), .moveDown(.menu), .dropped(before: nil)] {
            #expect(S.sent(workspacesReduce(state: &state, action: .folder(S.infra, action))).isEmpty)
        }

        #expect(state.folders.map(\.id) == [S.infra])
    }

    /// Each group's ends and agent are its own: This Mac's folders are greyed out while
    /// its agent does not answer, and the Mac's move all the same; with both answering,
    /// This Mac's last does not move down and the Mac's first does not move up.
    @Test func eachSectionsEndsAndAgentAreItsOwn() throws {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let macEmpty = WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)

        let ready = try #require(state.sidebarSections.first)

        #expect(ready.folders.map(\.canMoveUp) == [false, true])
        #expect(ready.folders.map(\.canMoveDown) == [true, false])
        #expect(S.sent(workspacesReduce(state: &state, action: .folder(S.emptyFolder, .moveDown(.menu)))).isEmpty)
        #expect(S.sent(workspacesReduce(state: &state, action: .folder(macInfra, .moveUp(.menu)))).isEmpty)

        state.catalog.machines[.thisMac]?.phase = .connecting

        let sections = state.sidebarSections
        let thisMac = try #require(sections.first)
        let mac = try #require(sections.last)

        #expect(thisMac.folders.map(\.canMoveUp) == [false, false])
        #expect(thisMac.folders.map(\.canMoveDown) == [false, false])
        #expect(mac.folders.map(\.canMoveUp) == [false, true])
        #expect(mac.folders.map(\.canMoveDown) == [true, false])

        let effects = workspacesReduce(state: &state, action: .folder(macEmpty, .moveUp(.menu)))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, folder: S.emptyFolderID, to: 0)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
    }

    // MARK: The old view

    /// This Mac in the old view has no folders, and a Mac in the list moves its own.
    @Test func theOldViewMovesAListedMachinesFolders() throws {
        var state = WorkspacesState.sample(ids: [1], selection: 1)
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let macEmpty = WorkspaceFolder.ID(machine: L.mac, folder: S.emptyFolderID)

        state.layoutPhase = .loaded
        state.remotes.machines = [L.work]
        state.catalog.machines[L.mac] = MachineCatalog(subscription: 1, asked: 1, seed: L.seed, build: .tests)
        workspacesReduce(state: &state, action: .catalog(.told(L.mac, .snapshot(S.withFolders()))))
        workspacesReduce(state: &state, action: .catalog(.replied(L.mac, .done(id: 1, revision: 3))))

        let thisMac = try #require(state.sidebarSections.first)

        #expect(thisMac.id == .thisMac)
        #expect(thisMac.folders.isEmpty)
        #expect(state.folders.map(\.id) == [macInfra, macEmpty])

        expect(.folder(S.infra, .moveDown(.menu)), on: &state)
        expect(.folder(S.infra, .dropped(before: nil)), on: &state)

        let effects = workspacesReduce(state: &state, action: .folder(macEmpty, .dropped(before: macInfra)))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, folder: S.emptyFolderID, to: 0)])
        #expect(state.folders.map(\.id) == [macEmpty, macInfra])
    }

    // MARK: The list's report

    /// The list's place counts the dragged folder still among them: down, up, to the
    /// end, onto itself and onto the next, which asks nothing; an offset that is not
    /// among them names nothing.
    @Test(arguments: [
        ([0], 2, [0], 2 as Int?),
        ([2], 0, [2], 0),
        ([0], 3, [0], nil),
        ([1], 1, [1], 1),
        ([1], 2, [1], 2),
        ([5], 1, [] as [Int], 1),
    ])
    func theListsReportNamesTheFoldersAndTheTarget(offsets: [Int], place: Int, dragged: [Int], target: Int?) {
        let folders = ["A", "B", "C"].enumerated().map { index, name in
            SidebarFolder.sample(id: String(format: "7E0F1A2B-3C4D-4E5F-8A6B-%012d", index + 1), name: name)
        }
        let drop = folders.drop(of: IndexSet(offsets), at: place)

        #expect(drop.dragged == dragged.map { folders[$0].id })
        #expect(drop.target == target.map { folders[$0].id })
    }

    // MARK: What stays

    /// The selected workspace stays selected in its moved folder, and which folders
    /// are collapsed stays, the selected one's too.
    @Test func theSelectionAndTheCollapsedFoldersStay() {
        var state = Self.threeFolders()

        workspacesReduce(state: &state, action: .selectWorkspace(3))
        workspacesReduce(state: &state, action: .folder(S.infra, .setExpanded(false)))
        workspacesReduce(state: &state, action: .folder(S.emptyFolder, .setExpanded(false)))

        workspacesReduce(state: &state, action: .folder(S.infra, .dropped(before: nil)))

        #expect(Self.names(state) == ["Empty", "Spare", "Infra"])
        #expect(state.selection == 3)
        #expect(state.selectedWorkspace?.folder == S.infraID)
        #expect(state.collapsedFolders == [S.infra, S.emptyFolder])

        workspacesReduce(state: &state, action: .folder(S.infra, .moveUp(.menu)))

        #expect(Self.names(state) == ["Empty", "Infra", "Spare"])
        #expect(state.selection == 3)
        #expect(state.collapsedFolders == [S.infra, S.emptyFolder])
    }

    /// The workspaces keep their folders, and the window's order follows the folders'.
    @Test func theWorkspacesGoWithTheirFolder() {
        var state = Self.threeFolders()

        workspacesReduce(state: &state, action: .moveWorkspaces([2], before: nil, in: SidebarRowsID(section: .thisMac, folder: Self.spareID)))
        workspacesReduce(state: &state, action: .folder(Self.spare, .dropped(before: S.infra)))

        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.sidebarSections.first?.folders.map { $0.workspaces.map(\.id) } == [[2], [3, 4], []])
    }

    /// A new order makes no new list: it keeps its scroll position and what is up in it.
    @Test func aMoveKeepsTheList() {
        var state = Self.threeFolders()
        let list = state.sidebarListID

        workspacesReduce(state: &state, action: .folder(Self.spare, .dropped(before: S.infra)))
        workspacesReduce(state: &state, action: .folder(S.emptyFolder, .moveUp(.menu)))

        #expect(Self.names(state) == ["Spare", "Empty", "Infra"])
        #expect(state.sidebarListID == list)
    }
}
