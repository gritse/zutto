//
//  SplitFocusTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The keyboard follows the focus inside an entry on screen: a pane focused there is
/// given it, or, with no terminal in the window, it is taken from the pane that has it;
/// the clipboard's sheet gives it back to the focused pane.
struct SplitFocusTests {
    private static func state() -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1, 2, 3], selected: 1, splits: [[1, 2]])]
        state.selection = 1
        state.isWindowActive = true

        return state
    }

    /// A pane focused on screen is given the keyboard, whether its terminal is there
    /// or not (`TerminalSessions.focus` takes it away then); another entry's view takes
    /// it when it lands.
    @Test func aPaneFocusedOnScreenIsGivenTheKeyboard() {
        var state = Self.state()

        state.workspaces[0].tabs[1].relay?.phase = .detached

        #expect(workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 2), .focusRequested), in: 1)).contains(.tabs(.focusTerminal(tabID(1, 2)))))
        #expect(state.focusedTab == tabID(1, 2))
        #expect(!workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 3), .select), in: 1)).contains(.tabs(.focusTerminal(tabID(1, 3)))))
    }

    /// A view that took the keyboard itself, the find bar the person clicked or a
    /// terminal, focuses its pane and keeps the keyboard: the window gives it none,
    /// which would take it from the find bar.
    @Test(arguments: [TabsAction.search(.tookKeyboard, in: tabID(1, 2)), .terminal(tabID(1, 2), .focused)])
    func aViewThatTookTheKeyboardKeepsIt(action: TabsAction) {
        var state = Self.state()

        let effects = workspacesReduce(state: &state, action: .tabs(action, in: 1))

        #expect(state.focusedTab == tabID(1, 2))
        #expect(!effects.contains(.tabs(.focusTerminal(tabID(1, 2)))))
    }

    /// The find bar of a pane that is not on screen focuses nothing.
    @Test func aFindBarOffScreenFocusesNothing() {
        var state = Self.state()

        workspacesReduce(state: &state, action: .tabs(.search(.tookKeyboard, in: tabID(1, 3)), in: 1))

        #expect(state.focusedTab == tabID(1, 1))
    }

    /// A new pane is shown before its view lands: the keyboard leaves the pane that
    /// had it, so nothing typed meanwhile goes there.
    @Test func aNewPaneOnScreenTakesTheKeyboardBeforeItsViewLands() {
        var state = CatalogWindowSamples.mirrored()

        let effects = workspacesReduce(state: &state, action: .tabs(.tab(tabID(1, 1), .split(.right)), in: 1))
        let new = state.focusedTab

        #expect(new != tabID(1, 1))
        #expect(state.shownTabs.count == 2)
        #expect(effects.contains(.tabs(.focusTerminal(new ?? tabID(1, 1)))))
    }

    /// Answering the sheet for a pane that is not focused gives the keyboard back to
    /// the focused one.
    @Test func theClipboardsSheetGivesTheKeyboardBackToTheFocusedPane() {
        var state = Self.state()

        state.workspaces[0].tabs[1].clipboard.wait(for: .write, text: "hi", asksForAttention: false)

        #expect(state.clipboardSheet?.tab == tabID(1, 2))

        let effects = workspacesReduce(state: &state, action: .clipboard(.answered(tabID(1, 2), number: 1, .deny)))

        #expect(effects.contains(.clipboard(.focus(tabID(1, 1)))))
        #expect(!effects.contains(.clipboard(.focus(tabID(1, 2)))))
    }

    /// The keyboard goes back to the focused pane also when the tab that asked is not
    /// on screen.
    @Test func theSheetOfATabOffScreenGivesTheKeyboardToTheFocusedPane() {
        var state = Self.state()

        state.workspaces[0].tabs[2].clipboard.wait(for: .write, text: "hi", asksForAttention: false)

        let effects = workspacesReduce(state: &state, action: .clipboard(.answered(tabID(1, 3), number: 1, .deny)))

        #expect(effects.contains(.clipboard(.focus(tabID(1, 1)))))
        #expect(!effects.contains(.clipboard(.focus(tabID(1, 3)))))
    }

    /// The focused pane's question comes first, then the others' in the layout's
    /// order.
    @Test func theSheetShowsTheFocusedPanesQuestionFirst() {
        var state = Self.state()

        state.workspaces[0].tabs[1].clipboard.wait(for: .write, text: "second", asksForAttention: false)
        state.workspaces[0].tabs[0].clipboard.wait(for: .write, text: "first", asksForAttention: false)

        #expect(state.clipboardSheet?.tab == tabID(1, 1))
    }

    /// A pane's image-paste note is its own, also beside the focused pane.
    @Test func eachPaneHasItsOwnImagePasteNote() {
        var state = Self.state()

        state.imagePaste.notes[tabID(1, 2)] = .sending(machine: "Playground", count: 1)

        #expect(state.shownPanes?.panes.map(\.imagePasteNote) == [nil, .sending(machine: "Playground", count: 1)])
        #expect(state.imagePasteContext(of: tabID(1, 2)).isShown)
    }

    /// A program that needs input in a pane on screen, focused or not, is quiet with
    /// the setting that keeps the tab in sight quiet; one in a tab out of sight is
    /// heard. The tabs' own reports are taken here, as a workspace of no catalog's.
    @Test func aPaneOnScreenIsQuietWithTheSetting() {
        var state = Self.state()

        state.workspaces[0].catalog = nil
        state.config = Config(values: ["attention-sound-in-focused-tab": ["false"]])

        let beside = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 2), .programStatusChanged(.claudeCode(.blocked))), in: 1))
        let away = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1, 3), .programStatusChanged(.claudeCode(.blocked))), in: 1))

        #expect(!beside.contains { if case .playSound = $0 { true } else { false } })
        #expect(away.contains { if case .playSound(_, tabID(1, 3)) = $0 { true } else { false } })
    }
}
