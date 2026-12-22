//
//  FoldersStepTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A folder's Move Up and Move Down, by its menu and by VoiceOver: one place among the
/// workspaces and folders where it is, both kinds. And what the list's own move of folders
/// names.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1, selected), Lab (2),
/// Infra with Play (3) and Build (4), and the empty folder Empty.
struct FoldersStepTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    private static let front = WorkspacesEffect.tabs(.focusTerminal(WorkspaceTab.ID(workspace: 1, number: 1)))

    @Test func moveUpGoesAboveTheWorkspaceAboveIt() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .moveUp(.menu)))

        #expect(S.sent(effects) == [.move(id: 2, folder: S.infraID, into: nil, to: 1)])
        #expect(effects.last == Self.front)
        #expect(state.sidebarOutline == "Work Infra(Play Build) Lab Empty()")
    }

    @Test func moveDownGoesBelowTheFolderBelowIt() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .folder(S.infra, .moveDown(.menu)))

        #expect(S.sent(effects) == [.move(id: 2, folder: S.infraID, into: nil, to: 3)])
        #expect(effects.last == Self.front)
        #expect(state.sidebarOutline == "Work Lab Empty() Infra(Play Build)")
    }

    /// Up to the top, one row at a time, and no further.
    @Test func moveUpEndsAtTheTop() throws {
        var state = S.foldersWindow()
        var asked: [Int] = []

        for _ in 0..<4 {
            asked.append(S.sent(workspacesReduce(state: &state, action: .folder(S.infra, .moveUp(.menu)))).count)
        }

        let infra = try #require(state.sidebarSections.first?.folders.first)

        #expect(asked == [1, 1, 0, 0])
        #expect(state.sidebarOutline == "Infra(Play Build) Work Lab Empty()")
        #expect(!infra.canMoveUp)
        #expect(infra.canMoveDown)
    }

    /// A folder below workspaces alone moves up; the last row does not move down.
    @Test func theEndsAreThoseOfBothKinds() throws {
        let folders = try #require(S.foldersWindow().sidebarSections.first).folders

        #expect(folders.map(\.canMoveUp) == [true, true])
        #expect(folders.map(\.canMoveDown) == [true, false])
    }

    /// VoiceOver's moves are the menu's, and leave the keyboard where it is, so that
    /// VoiceOver's cursor stays on the folder.
    @Test(arguments: [true, false])
    func voiceOversMoveLeavesTheKeyboard(isUp: Bool) {
        var menu = S.foldersWindow()
        var voiceOver = S.foldersWindow()
        let fromMenu = workspacesReduce(state: &menu, action: .folder(S.infra, isUp ? .moveUp(.menu) : .moveDown(.menu)))
        let fromVoiceOver = workspacesReduce(state: &voiceOver, action: .folder(S.infra, isUp ? .moveUp(.accessibility) : .moveDown(.accessibility)))

        #expect(fromMenu.contains(Self.front))
        #expect(!fromVoiceOver.contains(Self.front))
        #expect(S.sent(fromVoiceOver) == S.sent(fromMenu))
        #expect(voiceOver == menu)
    }

    @Test func nothingMovesWhileTheAgentDoesNotAnswer() throws {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let folders = try #require(state.sidebarSections.first).folders

        #expect(folders.map(\.canMoveUp) == [false, false])
        #expect(folders.map(\.canMoveDown) == [false, false])

        expect(.folder(S.infra, .moveUp(.menu)), on: &state, effects: [Self.front])
    }

    @Test func aMacsFolderIsAskedOfItsAgentAlone() {
        var state = S.foldersOnBoth()
        let macInfra = WorkspaceFolder.ID(machine: L.mac, folder: S.infraID)
        let effects = workspacesReduce(state: &state, action: .folder(macInfra, .moveDown(.menu)))

        #expect(S.sent(effects, to: L.mac) == [.move(id: 2, folder: S.infraID, into: nil, to: 3)])
        #expect(S.sent(effects, to: .thisMac).isEmpty)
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
}
