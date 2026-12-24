//
//  FoldersCommandTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoClient
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// File ▸ New Folder… (⇧⌘N): it aims at the selected workspace's group, This Mac's with
/// none selected, as New Workspace does; it is greyed out where that group takes no
/// folder, and while a question is up already.
struct FoldersCommandTests {
    private typealias S = CatalogWindowSamples
    private typealias L = ListedMachineSamples

    @Test func itIsOnShiftCommandN() {
        #expect(Keybindings()[.newFolder] == KeyStroke(trigger: "cmd+shift+n"))
        #expect(AppCommand(configName: "new_folder") == .newFolder)
    }

    @Test func itAsksANameInTheSelectedWorkspacesGroup() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .selectWorkspace(6))

        #expect(state.newFolderSection == .machine(L.work.id))

        expect(command: .newFolder, on: &state) {
            $0.newFolderPrompt = NewFolderPrompt(section: .machine(L.work.id))
        }
    }

    @Test func withNoSelectionItAimsAtThisMac() {
        var state = S.foldersOnBoth()

        state.selection = nil

        #expect(state.newFolderSection == .thisMac)
        #expect(AppCommand.newFolder.isEnabled(in: state))
    }

    /// In the old view This Mac takes no folder, but a machine's group does.
    @Test func inTheOldViewItIsEnabledForAMachinesWorkspaceAlone() {
        var state = S.foldersOnBoth()

        state.catalog.machines[.thisMac] = nil
        state.workspaces.removeAll { $0.machine == nil }
        state.selection = nil

        #expect(!AppCommand.newFolder.isEnabled(in: state))

        workspacesReduce(state: &state, action: .selectWorkspace(5))

        #expect(AppCommand.newFolder.isEnabled(in: state))
    }

    @Test func aMachineWhoseAgentDoesNotAnswerTakesNoFolder() {
        var state = S.foldersOnBoth()

        workspacesReduce(state: &state, action: .selectWorkspace(5))
        state.catalog.machines[L.mac]?.phase = .connecting

        #expect(!AppCommand.newFolder.isEnabled(in: state))
    }

    /// A second question would take the first one's place, and its workspace.
    @Test func itIsGreyedOutWhileAQuestionIsUp() {
        var state = S.foldersWindow()

        workspacesReduce(state: &state, action: .workspace(2, .moveToNewFolderRequested))

        #expect(!AppCommand.newFolder.isEnabled(in: state))
        #expect(state.newFolderPrompt?.workspace == 2)
    }
}
