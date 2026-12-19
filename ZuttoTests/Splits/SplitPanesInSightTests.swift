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
}
