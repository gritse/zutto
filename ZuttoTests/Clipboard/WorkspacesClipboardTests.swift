//
//  WorkspacesClipboardTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// A program's clipboard question in the window: a hidden tab asks for attention as
/// one whose program needs input, the shown one has the clipboard looked at, and what
/// waits follows the tab's view, session and the settings.
struct WorkspacesClipboardTests {
    private static let asking = tabID(1, 1)

    /// One workspace with two tabs on the relay, the second shown.
    private static func window(config: Config = Config()) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.config = config
        state.workspaces[0] = Workspace.sample(id: 1, tabs: [1, 2], selected: 2)

        for index in state.workspaces[0].tabs.indices {
            state.workspaces[0].tabs[index].relay = TabRelay(phase: .attached)
        }

        return state
    }

    private static func clipboard(of state: WorkspacesState) -> TabClipboard {
        state.workspaces[0].tabs[0].clipboard
    }

    @Test func readInAHiddenTabAsksForAttentionAsAProgramThatNeedsInput() {
        var state = Self.window()

        let effects = workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .read)))

        #expect(effects == [.playSound(.bundled("attention-needs-input"), for: Self.asking)])
        #expect(state.workspaces[0].tabs[0].attention == .needsInput)
        #expect(state.workspaces[0].tabs[0].signal == .needsInput)
        #expect(state.clipboardQuestion == nil)
    }

    @Test func hiddenTabThatIsShownHasTheClipboardLookedAtAndTheSheetFollows() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .read)))

        let effects = workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))

        #expect(effects.contains(.clipboard(.look(Self.asking, number: 1))))

        workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret")))

        #expect(state.clipboardQuestion == ClipboardQuestion(number: 1, kind: .read, text: "secret"))
    }

    @Test func answerEndsTheAttentionTheQuestionAskedFor() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))
        workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .read)))
        workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret")))

        let effects = workspacesReduce(state: &state, action: .clipboard(.answered(Self.asking, number: 1, .allow)))

        #expect(effects == [.clipboard(.reply(Self.asking, "secret")), .clipboard(.focus(Self.asking))])
        #expect(state.workspaces[0].tabs[0].attention == nil)
        #expect(state.clipboardQuestion == nil)
    }

    @Test func tabThatIsNoLongerShownForgetsWhatItsReadWasShown() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))
        workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .read)))
        workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret")))
        workspacesReduce(state: &state, action: .tabs(.goToTab(2), in: 1))

        #expect(Self.clipboard(of: state).waiting == [.read: ClipboardQuestion(number: 1, kind: .read)])
        #expect(state.clipboardQuestion == nil)
    }

    @Test func detachedTabHasItsReadRefusedAndItsWriteDropped() {
        var state = Self.window(config: Config(values: ["clipboard-write": ["ask"]]))

        workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .read)))
        workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .write("hi"))))

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(Self.asking, .detached), in: 1))

        #expect(effects.first == .clipboard(.refuse(Self.asking)))
        #expect(!Self.clipboard(of: state).isWaiting)
        #expect(state.workspaces[0].tabs[0].attention == nil)
    }

    @Test func tabWhoseSessionIsLostIsAskedAgainAfterwards() {
        var state = Self.window()

        state.workspaces[0].tabs[0].clipboard.allowed = [.read]

        workspacesReduce(state: &state, action: .tabs(.terminal(Self.asking, .sessionLost(.connectionLost)), in: 1))

        #expect(Self.clipboard(of: state).allowed.isEmpty)
    }

    @Test func allowanceOutlivesADetach() {
        var state = Self.window()

        state.workspaces[0].tabs[0].clipboard.allowed = [.read]

        workspacesReduce(state: &state, action: .tabs(.terminal(Self.asking, .detached), in: 1))

        #expect(Self.clipboard(of: state).allowed == [.read])
    }

    @Test func settingsReadAgainDecideWhatWaits() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .clipboard(.asked(Self.asking, .read)))

        let effects = workspacesReduce(state: &state, action: .config(.loaded(Config(values: ["clipboard-read": ["deny"]]))))

        #expect(effects.first == .clipboard(.refuse(Self.asking)))
        #expect(!Self.clipboard(of: state).isWaiting)
    }

    @Test func questionOfATabThatIsGoneDecidesNothing() {
        var state = Self.window()
        let before = state

        let effects = workspacesReduce(state: &state, action: .clipboard(.asked(tabID(1, 9), .read)))

        #expect(effects.isEmpty)
        #expect(state == before)
    }
}
