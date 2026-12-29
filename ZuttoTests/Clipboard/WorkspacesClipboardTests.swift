//
//  WorkspacesClipboardTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// A program's clipboard question in the window: a hidden tab asks for attention as
/// one whose program needs input, the shown one has the clipboard looked at, and what
/// waits follows the tab's view, session, shell and the settings.
struct WorkspacesClipboardTests {
    private static let asking = tabID(1, 1)
    private static let session = sessionID(1)

    private static func sessionID(_ number: Int) -> SessionID {
        SessionID(build: .debug, uuid: UUID(uuidString: "11111111-2222-3333-4444-55555555555\(number)") ?? UUID())
    }

    private static func read(_ tab: WorkspaceTab.ID = asking) -> WorkspacesAction {
        .clipboard(.asked(tab, .read(selection: "c"), asker: .program(42)))
    }

    private static let waitedReader = ClipboardReader(tab: asking, selection: "c", asker: .program(42), checksFirst: true)

    /// One workspace with two tabs on the relay, the second shown.
    private static func window(config: Config = Config()) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.config = config
        state.workspaces[0] = Workspace.sample(id: 1, tabs: [1, 2], selected: 2)

        for index in state.workspaces[0].tabs.indices {
            state.workspaces[0].tabs[index].relay = TabRelay(session: session, phase: .attached)
        }

        workspacesReduce(state: &state, action: .windowSized)

        return state
    }

    private static func clipboard(of state: WorkspacesState) -> TabClipboard {
        state.workspaces[0].tabs[0].clipboard
    }

    @Test func readInAHiddenTabAsksForAttentionAsAProgramThatNeedsInput() {
        var state = Self.window()

        let effects = workspacesReduce(state: &state, action: Self.read())

        #expect(effects == [.playSound(.bundled("attention-needs-input"), for: Self.asking)])
        #expect(state.workspaces[0].tabs[0].signal == .needsInput)
        #expect(state.clipboardQuestion == nil)
    }

    @Test func readInTheShownTabIsHeardOnlyOnceTheClipboardHadText() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))

        let asked = workspacesReduce(state: &state, action: Self.read())

        #expect(asked == [.clipboard(.look(Self.asking, number: 1))])

        let looked = workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret", isConcealed: false)))

        #expect(looked == [.playSound(.bundled("attention-needs-input"), for: Self.asking)])
        #expect(state.clipboardQuestion?.text == "secret")
    }

    @Test func hiddenTabThatIsShownHasTheClipboardLookedAtAndIsNotHeardTwice() {
        var state = Self.window()

        workspacesReduce(state: &state, action: Self.read())

        let shown = workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))
        let looked = workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret", isConcealed: false)))

        #expect(shown.contains(.clipboard(.look(Self.asking, number: 1))))
        #expect(looked.isEmpty)
        #expect(state.clipboardSheet?.shownText == "secret")
    }

    /// The person may be reading the sheet: a notice that is due meanwhile waits.
    @Test func sheetStaysWhenAnotherIsDueMeanwhile() {
        var state = Self.window()

        workspacesReduce(state: &state, action: Self.read())
        workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))
        workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret", isConcealed: false)))

        state.agentUpdateNotice = AgentUpdateNotice(machines: [AgentUpdateNotice.Machine(name: "Work", kind: .mac)])
        state.agentUpdateNoticeIsDue = true

        #expect(state.clipboardSheet != nil)
        #expect(state.agentUpdateNoticeToShow == nil)

        workspacesReduce(state: &state, action: .clipboard(.answered(Self.asking, number: 1, .deny)))

        #expect(state.clipboardSheet == nil)
        #expect(state.agentUpdateNoticeToShow != nil)
    }

    @Test func tabThatWaitsForItsMacShowsNoSheet() {
        var state = Self.window()

        workspacesReduce(state: &state, action: .tabs(.goToTab(1), in: 1))
        workspacesReduce(state: &state, action: Self.read())
        workspacesReduce(state: &state, action: .clipboard(.looked(Self.asking, number: 1, text: "secret", isConcealed: false)))

        state.workspaces[0].tabs[0].relay?.phase = .reconnecting(hasView: true)

        #expect(state.clipboardQuestion == nil)
        #expect(Self.clipboard(of: state).isWaiting)
    }

    @Test func detachedTabHasItsReadRefusedAndKeepsItsAllowance() {
        var state = Self.window()

        state.workspaces[0].tabs[0].clipboard.allowed = [.write]
        state.workspaces[0].tabs[0].clipboard.session = Self.session
        workspacesReduce(state: &state, action: Self.read())

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(Self.asking, .detached), in: 1))

        #expect(effects.first == .clipboard(.refuse(Self.waitedReader)))
        #expect(!Self.clipboard(of: state).isWaiting)
        #expect(Self.clipboard(of: state).allowed == [.write])
        #expect(state.workspaces[0].tabs[0].attention == nil)
    }

    @Test(arguments: [TabRelayPhase.lost(.connectionLost), .unattached, .rejoining])
    func tabWhoseSessionIsGoneOrLetGoOfAsksAgain(phase: TabRelayPhase) {
        var state = Self.window()

        state.workspaces[0].tabs[0].clipboard.allowed = [.read]
        state.workspaces[0].tabs[0].clipboard.session = Self.session
        state.workspaces[0].tabs[0].relay?.phase = phase

        workspacesReduce(state: &state, action: .windowSized)

        #expect(Self.clipboard(of: state).allowed.isEmpty)
    }

    /// A session put in the tab's place, as for one that was gone at launch, is a new
    /// shell: nothing it was allowed carries over.
    @Test func tabWithAnotherSessionAsksAgain() {
        var state = Self.window()

        state.workspaces[0].tabs[0].clipboard.allowed = [.read]
        state.workspaces[0].tabs[0].clipboard.session = Self.session
        workspacesReduce(state: &state, action: .windowSized)

        #expect(Self.clipboard(of: state).allowed == [.read])

        state.workspaces[0].tabs[0].relay?.session = Self.sessionID(2)

        workspacesReduce(state: &state, action: .windowSized)

        #expect(Self.clipboard(of: state).allowed.isEmpty)
    }

    @Test func readOfATabThatLeavesTheWindowIsRefused() {
        var state = Self.window()

        workspacesReduce(state: &state, action: Self.read())

        // Its shell ended after a while: the tab closes.
        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(Self.asking, .exited(code: 0, ranFor: .seconds(60))), in: 1))

        #expect(state.workspaces[0].tabs[id: Self.asking] == nil)

        #expect(effects.first == .clipboard(.refuse(Self.waitedReader)))
    }

    @Test func readThatWaitsWhenTheAppQuitsIsRefused() {
        var state = Self.window()

        workspacesReduce(state: &state, action: Self.read())

        let effects = workspacesReduce(state: &state, action: .appWillQuit)

        #expect(effects.first == .clipboard(.refuse(Self.waitedReader)))
        #expect(!Self.clipboard(of: state).isWaiting)
    }

    @Test func settingsReadAgainDecideWhatWaitsAndDenyTakesTheAllowance() {
        var state = Self.window()

        state.workspaces[0].tabs[1].clipboard.allowed = [.read]
        state.workspaces[0].tabs[1].clipboard.session = Self.session
        workspacesReduce(state: &state, action: Self.read())

        let effects = workspacesReduce(state: &state, action: .config(.loaded(Config(values: ["clipboard-read": ["deny"]]))))

        #expect(effects.first == .clipboard(.refuse(Self.waitedReader)))
        #expect(!Self.clipboard(of: state).isWaiting)
        #expect(state.workspaces[0].tabs[1].clipboard.allowed.isEmpty)
    }

    @Test func questionOfATabThatIsGoneDecidesNothing() {
        var state = Self.window()
        let before = state

        let effects = workspacesReduce(state: &state, action: Self.read(tabID(1, 9)))

        #expect(effects.isEmpty)
        #expect(state == before)
    }
}
