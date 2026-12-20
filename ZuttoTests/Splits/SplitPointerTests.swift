//
//  SplitPointerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// `focus-follows-mouse`: the pointer moving over a pane focuses it and gives it the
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
        workspacesReduce(state: &state, action: .tabs(.tab(tab, .pointerMoved), in: tab.workspace))
    }

    @Test func thePaneUnderThePointerIsFocusedAndGivenTheKeyboard() {
        var state = Self.state()

        let effects = Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 2))
        #expect(effects.contains(.tabs(.focusTerminal(tabID(1, 2)))))
    }

    /// Only a pane that is not focused, in a split, with the setting on, says when the
    /// pointer moves over it: no move runs the reducer otherwise.
    @Test func onlyAPaneThatMayFollowThePointerHearsIt() {
        var state = Self.state()

        #expect(state.shownPanes?.panes.map(\.followsPointer) == [false, true])

        state.config = Config()

        #expect(state.shownPanes?.panes.map(\.followsPointer) == [false, false])

        state.config = Config(values: ["focus-follows-mouse": ["true"]])
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .select), in: 1))

        #expect(state.shownPanes?.panes.map(\.followsPointer) == [false])
    }

    @Test func offByDefault() {
        var state = Self.state()

        state.config = Config()

        #expect(Self.enter(tabID(1, 2), in: &state).isEmpty)
        #expect(state.focusedTab == tabID(1, 1))
    }

    /// A sheet or an alert has the keyboard (the window is not key), a rename popover
    /// is up (which leaves the window key), the clipboard's sheet or a question waits,
    /// a divider is being dragged, or the focused pane's find bar is open: the pointer
    /// takes nothing.
    @Test(arguments: ["notKey", "inactive", "tabRename", "workspaceRename", "question", "clipboardSheet", "dividerDrag", "findBar"])
    func thePointerTakesNothingWhileSomethingElseHasTheKeyboard(holder: String) {
        var state = Self.state()

        switch holder {
        case "notKey": state.isWindowKey = false
        case "tabRename": workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))
        case "workspaceRename": workspacesReduce(state: &state, action: .workspace(1, .renameBegan))
        case "inactive": state.isWindowActive = false
        case "question": state.closing.confirmation = CloseConfirmation(target: .tab(tabID(1, 1)), processNames: ["vim"])
        case "clipboardSheet": state.workspaces[0].tabs[0].clipboard.wait(for: .write, text: "hi", asksForAttention: false)
        case "dividerDrag": state.splitResize = SplitResize(split: state.workspaces[0].splits[0].id, path: [], ratio: 0.3, sessions: state.workspaces[0].splits[0].sessions)
        default: state.workspaces[0].tabs[0].search = TabSearch()
        }

        #expect(Self.enter(tabID(1, 2), in: &state).isEmpty)
        #expect(state.focusedTab == tabID(1, 1))
    }

    /// Two rename popovers that overlap for a moment, the second up before the first
    /// went: the pointer takes nothing until both went.
    @Test func overlappingRenamePopoversAreEachKept() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))
        workspacesReduce(state: &state, action: .workspace(1, .renameBegan))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameEnded), in: 1))
        Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 1))

        workspacesReduce(state: &state, action: .workspace(1, .renameEnded))
        Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 2))
    }

    /// The same popover opened again before the first said it went: the pointer takes
    /// nothing until both said it.
    @Test func aPopoverReopenedQuicklyIsCountedTwice() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))
        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameEnded), in: 1))

        #expect(state.isRenaming)

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameEnded), in: 1))

        #expect(!state.isRenaming)
    }

    /// A popover whose anchor is not on screen any more counts for nothing, as SwiftUI
    /// may not say that it went: the strip hidden, or its tab gone.
    @Test(arguments: [false, true])
    func aPopoverWhoseAnchorWentCountsForNothing(tabGone: Bool) {
        var state = Self.state()

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))

        #expect(state.isRenaming)

        if tabGone {
            state.workspaces[0].tabs.removeAll { $0.id == tabID(1, 3) }
        } else {
            state.config = Config(values: ["focus-follows-mouse": ["true"], "window-show-tab-bar": ["never"]])
        }

        #expect(!state.isRenaming)

        Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 2))
    }

    /// A popover whose anchor left the screen is forgotten after the next action, so
    /// that it does not count again once the anchor is back; and one of a tab that is
    /// no entry of the strip, as a pane that is not its split's first, at once.
    @Test func aPopoverOffScreenIsForgotten() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .renameBegan), in: 1))
        state.config = Config(values: ["focus-follows-mouse": ["true"], "window-show-tab-bar": ["never"]])
        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))

        #expect(state.renamePopovers.isEmpty)

        state.config = Config(values: ["focus-follows-mouse": ["true"]])

        #expect(!state.isRenaming)

        workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .renameBegan), in: 1))

        #expect(state.renamePopovers.isEmpty)
    }

    /// The window that gets the keyboard back lets the pointer focus again.
    @Test func aWindowKeyAgainLetsThePointerFocus() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: false))
        Self.enter(tabID(1, 2), in: &state)

        #expect(state.focusedTab == tabID(1, 1))

        workspacesReduce(state: &state, action: .windowKeyChanged(isKey: true))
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
