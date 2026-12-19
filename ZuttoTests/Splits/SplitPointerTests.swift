//
//  SplitPointerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// `focus-follows-mouse`: the pointer coming into a pane focuses it and gives it the
/// keyboard, only when the setting is on and nothing else holds the keyboard.
struct SplitPointerTests {
    /// Panes 1 and 2 of a split on screen, the focus in 1, the setting on.
    private static func state() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1, 2, 3], selected: 1, splits: [[1, 2]])]
        state.selection = 1
        state.config = Config(values: ["focus-follows-mouse": ["true"]])

        return state
    }

    private static func enter(_ tab: WorkspaceTab.ID, in state: inout WorkspacesState) -> [WorkspacesEffect] {
        workspacesReduce(state: &state, action: .tabs(.tab(tab, .pointerEntered), in: tab.workspace))
    }

    @Test func thePaneUnderThePointerIsFocusedAndGivenTheKeyboard() {
        var state = Self.state()

        let effects = Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 2))
        #expect(effects.contains(.tabs(.focusTerminal(tabID(1, 2)))))
    }

    @Test func offByDefault() {
        var state = Self.state()

        state.config = Config()

        #expect(Self.enter(tabID(1, 2), in: &state).isEmpty)
        #expect(state.focusedTab == tabID(1, 1))
    }

    /// A popover, a sheet or an alert has the keyboard, a question waits, or the
    /// focused pane's find bar is open: the pointer takes nothing.
    @Test(arguments: ["notKey", "inactive", "renaming", "question", "findBar"])
    func thePointerTakesNothingWhileSomethingElseHasTheKeyboard(holder: String) {
        var state = Self.state()

        switch holder {
        case "notKey": state.isWindowKey = false
        case "inactive": state.isWindowActive = false
        case "renaming": workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))
        case "question": state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["vim"])
        default: state.workspaces[0].tabs[0].search = TabSearch()
        }

        #expect(Self.enter(tabID(1, 2), in: &state).isEmpty)
        #expect(state.focusedTab == tabID(1, 1))
    }

    /// The rename popover gone, the pointer focuses again.
    @Test func aRenameThatEndedLetsThePointerFocusAgain() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .workspace(1, .renameBegan))

        #expect(state.isRenaming)

        workspacesReduce(state: &state, action: .workspace(1, .renameEnded))
        Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 2))
    }

    /// A pane that is not on screen, or the focused one, is not focused by it.
    @Test func onlyAnotherPaneOnScreen() {
        var state = Self.state()

        #expect(Self.enter(tabID(1, 3), in: &state).isEmpty)
        #expect(Self.enter(tabID(1, 1), in: &state).isEmpty)
        #expect(state.focusedTab == tabID(1, 1))
    }

    @Test func theWindowSaysWhenItHasTheKeyboard() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: false))

        #expect(!state.isWindowKey)
    }
}
