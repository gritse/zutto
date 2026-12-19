//
//  SplitPanesInSightTests.swift
//  ZuttoTests
//

import AppKit
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// Every pane on screen is in sight: seen when its program finishes, kept quiet with
/// the setting that keeps the focused tab quiet, given the keyboard when the focus
/// moves to it, and split only in a catalog's workspace.
struct SplitPanesInSightTests {
    private static func state() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1, 2, 3], selected: 1, splits: [[1, 2]])]
        state.selection = 1
        state.isWindowActive = true

        return state
    }

    @Test func aProgramThatFinishesInAPaneOnScreenIsSeen() {
        var state = Self.state()

        state.workspaces[0].tabs[1].status = .claudeCode(.done)
        state.workspaces[0].tabs[2].status = .claudeCode(.done)

        workspacesReduce(state: &state, action: .tabs(.focusTerminal, in: 1))

        #expect(state.workspaces[0].tabs[1].outcomeWasSeen)
        #expect(!state.workspaces[0].tabs[2].outcomeWasSeen)
    }

    @Test func thePanesInSightAreThoseOfTheFocusedEntryInAnActiveWindow() {
        var state = Self.state()

        #expect(state.tabsInSight == [tabID(1, 1), tabID(1, 2)])

        state.isWindowActive = false

        #expect(state.tabsInSight.isEmpty)
        #expect(state.shownTabs == [tabID(1, 1), tabID(1, 2)])
    }

    /// The focus moved to a pane on screen: its view is given the keyboard. Once
    /// another entry is chosen, its view takes it when it lands in the window.
    @Test func aPaneFocusedOnScreenIsGivenTheKeyboard() {
        var state = Self.state()

        let effects = workspacesReduce(state: &state, action: .tabs(.selectPane(.next), in: 1))

        #expect(effects.contains(.tabs(.focusTerminal(tabID(1, 2)))))

        let other = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .select), in: 1))

        #expect(!other.contains(.tabs(.focusTerminal(tabID(1, 3)))))
    }

    /// Only a catalog's workspace can split: this Mac's in the old view cannot.
    @Test func splittingIsOffWithoutACatalog() {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1], selected: 1)]
        state.selection = 1

        #expect(!state.canSplit)
        #expect(AppCommand.newSplit(.right).action(in: state) == nil)
        #expect(!AppCommand.goToSplit(.next).isEnabled(in: state))
    }

    @Test func theSplitKeysAreGhosttys() {
        let keys = Keybindings()

        #expect(keys[.newSplit(.right)]?.symbols == "⌘D")
        #expect(keys[.newSplit(.down)]?.symbols == "⇧⌘D")
        #expect(keys[.goToSplit(.previous)]?.symbols == "⌘[")
        #expect(keys[.goToSplit(.next)]?.symbols == "⌘]")
        #expect(keys.unreadable.isEmpty)
        #expect(AppCommand(configName: "goto_split:next") == .goToSplit(.next))
    }

    @Test func theDimmingIsGhosttysWithinItsBounds() {
        #expect(Config().unfocusedSplitOpacity == 0.7)
        #expect(Config(values: ["unfocused-split-opacity": ["0.01"]]).unfocusedSplitOpacity == 0.15)
        #expect(Config(values: ["unfocused-split-opacity": ["3"]]).unfocusedSplitOpacity == 1)
        #expect(Config().splitsInheritDirectory)
        #expect(Config(values: ["unfocused-split-fill": ["#ff0000"]]).unfocusedSplitFill.redComponent == 1)
    }
}
