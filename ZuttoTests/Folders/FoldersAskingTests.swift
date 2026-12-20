//
//  FoldersAskingTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the person asks of a catalog's folders: a new folder, its name asked first,
/// with a workspace in it or not; a workspace moved into a folder or out of its own.
/// Each is asked of the agent and shown at once; nothing is asked while the agent
/// does not answer.
///
/// The window: Work (1, selected), Lab (2), and Infra with Play (3) and Build (4),
/// and the empty folder Empty.
struct FoldersAskingTests {
    private typealias S = CatalogWindowSamples

    private static let infra = WorkspaceFolder.ID(machine: .thisMac, folder: S.infraID)
    private static let empty = WorkspaceFolder.ID(machine: .thisMac, folder: S.emptyFolderID)

    private static func window() -> WorkspacesState {
        var state = S.mirrored(S.withFolders())

        workspacesReduce(state: &state, action: .selectWorkspace(1))

        return state
    }

    /// The first id the window makes from its seed, which a new folder gets.
    private static func firstID() -> String {
        var known = MachineCatalog(seed: S.seed)

        return known.makeID() ?? ""
    }

    // MARK: New Folder…

    @Test func newFolderOnTheHeaderAsksTheNameFirst() {
        var state = Self.window()

        expect(.machine(.thisMac, .newFolderRequested), on: &state) {
            $0.newFolderPrompt = NewFolderPrompt(section: .thisMac)
        }
    }

    @Test func theNameMakesTheFolderLastAndShowsItAtOnce() {
        var state = Self.window()
        let prompt = NewFolderPrompt(section: .thisMac)

        state.newFolderPrompt = prompt

        let effects = workspacesReduce(state: &state, action: .newFolderNamed("  Ops ", for: prompt))
        let folder = CatalogFolder(id: Self.firstID(), name: "Ops")

        #expect(S.sent(effects) == [.create(id: 2, folder: folder)])
        #expect(state.newFolderPrompt == nil)
        #expect(state.folders.map(\.name) == ["Infra", "Empty", "Ops"])
        #expect(effects.contains(.tabs(.focusTerminal(WorkspaceTab.ID(workspace: 1, number: 1)))))
    }

    /// A name of which nothing is left is "New Folder".
    @Test func anEmptyNameIsNewFolder() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .newFolderNamed(" ", for: NewFolderPrompt(section: .thisMac)))

        #expect(S.sent(effects) == [.create(id: 2, folder: CatalogFolder(id: Self.firstID(), name: "New Folder"))])
    }

    @Test func cancellingMakesNothingAndGivesTheKeyboardBack() {
        var state = Self.window()

        state.newFolderPrompt = NewFolderPrompt(section: .thisMac)

        expect(.newFolderCancelled, on: &state, effects: [.tabs(.focusTerminal(WorkspaceTab.ID(workspace: 1, number: 1)))]) {
            $0.newFolderPrompt = nil
        }
    }

    /// Move to Folder ▸ New Folder… asks the name, and then makes the folder with the
    /// workspace in it.
    @Test func aNewFolderForAWorkspaceTakesItIn() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .workspace(2, .moveToNewFolderRequested))

        #expect(state.newFolderPrompt == NewFolderPrompt(section: .thisMac, workspace: 2))

        let effects = workspacesReduce(state: &state, action: .newFolderNamed("Ops", for: NewFolderPrompt(section: .thisMac, workspace: 2)))
        let folder = CatalogFolder(id: Self.firstID(), name: "Ops")

        #expect(S.sent(effects) == [.create(id: 2, folder: folder), .move(id: 3, workspace: S.labID, into: folder.id, to: 0)])
        #expect(state.workspaces[id: 2]?.folder == folder.id)
        #expect(state.workspaces.map(\.id) == [1, 3, 4, 2])
    }

    /// Nothing is asked, and no question put up, while the agent does not answer.
    @Test func noFolderIsAskedForWhileTheAgentDoesNotAnswer() {
        var state = Self.window()

        state.catalog.machines[.thisMac]?.phase = .connecting

        expect(.machine(.thisMac, .newFolderRequested), on: &state)
        expect(.workspace(2, .moveToNewFolderRequested), on: &state)
    }

    // MARK: Moving

    /// Into another folder, a workspace is its last.
    @Test func moveToFolderPutsTheWorkspaceLastThere() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .workspace(1, .moveToFolder(S.infraID)))

        #expect(S.sent(effects) == [.move(id: 2, workspace: CatalogSamples.workspaceID, into: S.infraID, to: 2)])
        #expect(state.workspaces.map(\.id) == [2, 3, 4, 1])
        #expect(state.workspaces[id: 1]?.folder == S.infraID)
        #expect(state.selection == 1)
    }

    /// Out of its folder, a workspace is the last of the loose ones.
    @Test func removeFromFolderPutsItLastAmongTheLoose() {
        var state = Self.window()
        let effects = workspacesReduce(state: &state, action: .workspace(3, .removeFromFolder))

        #expect(S.sent(effects) == [.move(id: 2, workspace: S.otherWorkspaceID, into: nil, to: 2)])
        #expect(state.workspaces.map(\.id) == [1, 2, 3, 4])
        #expect(state.workspaces[id: 3]?.folder == nil)
    }

    @Test func aFolderTheCatalogLacksIsNotAsked() {
        var state = Self.window()

        expect(.workspace(1, .moveToFolder(S.labID)), on: &state)
    }

    // MARK: File ▸ New Folder…

    /// It aims at the selected workspace's group, as New Workspace does.
    @Test func theCommandAsksANameInTheSelectedWorkspacesGroup() {
        var state = Self.window()

        #expect(AppCommand.newFolder.isEnabled(in: state))

        expect(command: .newFolder, on: &state) {
            $0.newFolderPrompt = NewFolderPrompt(section: .thisMac)
        }
    }

    @Test func theCommandIsOnShiftCommandN() {
        #expect(Keybindings()[.newFolder] == KeyStroke(trigger: "cmd+shift+n"))
        #expect(AppCommand(configName: "new_folder") == .newFolder)
    }
}
