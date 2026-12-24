//
//  FoldersAskingTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the person asks of a catalog's folders: a new folder, its name asked first,
/// with a workspace in it or not, made once for each question; a workspace moved into
/// a folder or out of its own. Each is asked of the agent and shown at once, and the
/// keyboard goes back to the terminal; nothing is asked while the agent does not
/// answer, and a refusal subscribes again.
///
/// The window (`CatalogWindowSamples.foldersWindow()`): Work (1, selected), Lab (2),
/// and Infra with Play (3) and Build (4), and the empty folder Empty.
struct FoldersAskingTests {
    private typealias S = CatalogWindowSamples

    /// The terminal in front, which the keyboard goes back to.
    private static let front = WorkspacesEffect.tabs(.focusTerminal(WorkspaceTab.ID(workspace: 1, number: 1)))

    /// The first id the window makes from its seed, which a new folder gets.
    private static func firstID() -> String {
        var known = MachineCatalog(seed: S.seed)

        return known.makeID() ?? ""
    }

    /// The window with a question up.
    private static func asking(_ prompt: NewFolderPrompt = NewFolderPrompt(section: .thisMac)) -> WorkspacesState {
        var state = S.foldersWindow()

        state.newFolderPrompt = prompt

        return state
    }

    // MARK: New Folder…

    @Test func newFolderOnTheHeaderAsksTheNameFirst() {
        var state = S.foldersWindow()

        expect(.machine(.thisMac, .newFolderRequested), on: &state) {
            $0.newFolderPrompt = NewFolderPrompt(section: .thisMac)
        }
    }

    @Test func theNameMakesTheFolderLastAndShowsItAtOnce() {
        var state = Self.asking()
        let effects = workspacesReduce(state: &state, action: .newFolderNamed("  Ops "))
        let folder = CatalogFolder(id: Self.firstID(), name: "Ops")

        #expect(S.sent(effects) == [.create(id: 2, folder: folder)])
        #expect(state.newFolderPrompt == nil)
        #expect(state.folders.map(\.name) == ["Infra", "Empty", "Ops"])
        #expect(effects.contains(Self.front))
    }

    /// A name of which nothing is left is the default one.
    @Test func anEmptyNameIsNewFolder() {
        var state = Self.asking()
        let effects = workspacesReduce(state: &state, action: .newFolderNamed(" "))

        #expect(S.sent(effects) == [.create(id: 2, folder: CatalogFolder(id: Self.firstID(), name: WorkspaceFolder.defaultName))])
    }

    /// One question makes one folder, whatever answers it twice.
    @Test func createTwiceMakesOneFolder() {
        var state = Self.asking()
        let first = workspacesReduce(state: &state, action: .newFolderNamed("Ops"))
        let second = workspacesReduce(state: &state, action: .newFolderNamed("Ops"))

        #expect(S.sent(first).count == 1)
        #expect(S.sent(second).isEmpty)
        #expect(state.folders.count == 3)
    }

    @Test func cancellingMakesNothingAndGivesTheKeyboardBack() {
        var state = Self.asking()

        expect(.newFolderCancelled, on: &state, effects: [Self.front]) {
            $0.newFolderPrompt = nil
        }
    }

    /// Move to Folder ▸ New Folder… asks the name, and then makes the folder with the
    /// workspace in it.
    @Test func aNewFolderForAWorkspaceTakesItIn() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .workspace(2, .moveToNewFolderRequested))

        #expect(state.newFolderPrompt == NewFolderPrompt(section: .thisMac, workspace: 2))

        let effects = workspacesReduce(state: &state, action: .newFolderNamed("Ops"))
        let folder = CatalogFolder(id: Self.firstID(), name: "Ops")

        #expect(S.sent(effects) == [.create(id: 2, folder: folder), .move(id: 3, workspace: S.labID, into: folder.id, to: 0)])
        #expect(state.workspaces[id: 2]?.folder == folder.id)
        #expect(state.workspaces.map(\.id) == [1, 3, 4, 2])
    }

    /// A workspace that went while the question was up: the folder is made alone.
    @Test func aNewFolderWhoseWorkspaceWentIsMadeAlone() {
        var state = Self.asking(NewFolderPrompt(section: .thisMac, workspace: 9))
        let effects = workspacesReduce(state: &state, action: .newFolderNamed("Ops"))

        #expect(S.sent(effects) == [.create(id: 2, folder: CatalogFolder(id: Self.firstID(), name: "Ops"))])
    }

    /// The agent that stopped answering while the question was up is asked nothing;
    /// the question goes.
    @Test func createWhileTheAgentDoesNotAnswerAsksNothing() {
        var state = Self.asking()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let effects = workspacesReduce(state: &state, action: .newFolderNamed("Ops"))

        #expect(S.sent(effects).isEmpty)
        #expect(state.newFolderPrompt == nil)
        #expect(state.folders.count == 2)
    }

    /// A folder made in a collapsed group expands the group, so that it is in sight.
    @Test func aFolderMadeInACollapsedGroupExpandsIt() {
        var state = Self.asking()

        state.collapsedSections = [.thisMac]
        workspacesReduce(state: &state, action: .newFolderNamed("Ops"))

        #expect(state.collapsedSections.isEmpty)
    }

    /// Nothing is asked, and no question put up, while the agent does not answer.
    @Test func noFolderIsAskedForWhileTheAgentDoesNotAnswer() {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        expect(.machine(.thisMac, .newFolderRequested), on: &state)
        expect(.workspace(2, .moveToNewFolderRequested), on: &state)
    }

    /// A group with the most folders takes no more: New Folder… is greyed out.
    @Test func aGroupWithTheMostFoldersTakesNoMore() {
        var catalog = S.withFolders()

        catalog.items += (catalog.folders.count..<CatalogLimits.folders).map { index in
            .folder(CatalogFolder(id: String(format: "7E0F1A2B-3C4D-4E5F-8A6B-%012d", index + 100), name: "F\(index)"))
        }

        var state = S.mirrored(catalog)

        #expect(!state.takesNewFolders(in: .thisMac))

        expect(.machine(.thisMac, .newFolderRequested), on: &state)
    }

    // MARK: Moving

    /// Into another folder, a workspace is its last, and the keyboard goes back to the
    /// terminal.
    @Test func moveToFolderPutsTheWorkspaceLastThere() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .workspace(1, .moveToFolder(S.infraID)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: CatalogSamples.workspaceID, into: S.infraID, to: 2)])
        #expect(state.workspaces.map(\.id) == [2, 3, 4, 1])
        #expect(state.workspaces[id: 1]?.folder == S.infraID)
        #expect(state.selection == 1)
        #expect(effects.contains(Self.front))
    }

    /// Out of its folder, a workspace is right below the folder.
    @Test func removeFromFolderPutsItRightBelowTheFolder() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .workspace(3, .removeFromFolder))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 3)])
        #expect(state.workspaces.map(\.id) == [1, 2, 4, 3])
        #expect(state.workspaces[id: 3]?.folder == nil)
        #expect(effects.contains(Self.front))
    }

    @Test(arguments: [WorkspaceAction.moveToFolder(S.infraID), .removeFromFolder])
    func moveWhileTheAgentDoesNotAnswerAsksNothing(action: WorkspaceAction) {
        var state = S.foldersWindow()

        state.catalog.machines[.thisMac]?.phase = .connecting

        let effects = workspacesReduce(state: &state, action: .workspace(3, action))

        #expect(S.sent(effects).isEmpty)
        #expect(state.workspaces[id: 3]?.folder == S.infraID)
    }

    @Test func aFolderTheCatalogLacksIsNotAsked() {
        var state = S.foldersWindow()
        let effects = workspacesReduce(state: &state, action: .workspace(1, .moveToFolder(S.labID)))

        #expect(S.sent(effects).isEmpty)
    }

    /// A folder ask the agent refuses has the window subscribe again from 0, whose
    /// snapshot settles it.
    @Test func aRefusedFolderAskSubscribesAgain() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .workspace(1, .moveToFolder(S.infraID)))

        let effects = workspacesReduce(state: &state, action: .catalog(.replied(.thisMac, .notApplicable(id: 2, "no folder \(S.infraID)"))))

        #expect(S.sent(effects) == [.subscribe(id: 3, since: 0)])
    }
}
