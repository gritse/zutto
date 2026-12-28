//
//  TabRelayTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay

/// Which tabs the state records as on the relay: the ones that were opened while the
/// settings said so, however they were opened.
struct TabRelayTests {
    private static let relayed = Config(values: ["background-sessions": ["true"]])

    /// Workspace 1 with tabs 1 and 2, opened without the setting, in a window whose
    /// settings are `config`.
    private func makeState(config: Config) -> WorkspacesState {
        var state = WorkspacesState.sample(ids: [1], selection: 1)

        state.workspaces[0] = .sample(tabs: [1, 2], selected: 1)
        state.config = config

        return state
    }

    private func relays(in state: WorkspacesState) -> [TabRelay?] {
        state.allTabs.map(\.relay)
    }

    // MARK: A new tab

    @Test func tabAddedWithTheSettingIsOnTheRelayWithItsFirstView() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        addTab(to: &workspace, directory: nil, behindRelay: true)

        #expect(workspace.tabs.map(\.relay) == [nil, TabRelay(phase: .attached, viewCount: 1)])
    }

    /// The effect that starts a tab's session says which way its shell runs, so the
    /// session is made as the state has the tab.
    @Test(arguments: [(true, TabShellKind.relayed), (false, .direct)])
    func sessionOfANewTabIsStartedTheWayTheTabIsInTheState(behindRelay: Bool, kind: TabShellKind) {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        let effects = addTab(to: &workspace, directory: nil, behindRelay: behindRelay)

        #expect(workspace.tabs.last?.shellKind == kind)
        #expect(effects == [.startSession(tabID(2), kind)])
    }

    @Test func tabAddedWithoutTheSettingIsNotOnTheRelay() {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        addTab(to: &workspace, directory: nil, behindRelay: false)

        #expect(workspace.tabs.map(\.relay) == [nil, nil])
    }

    /// A new tab of this Mac is never behind the relay, whatever the setting says:
    /// this Mac's sessions are its catalog's, whose tabs the agent is asked for.
    @Test(arguments: [TabsAction.newTab, .newTabDirectoryChecked("/tmp")])
    func newTabOfThisMacIsNeverBehindTheRelay(action: TabsAction) {
        var relayed = Workspace.sample()
        var plain = Workspace.sample()

        tabsReduce(workspace: &relayed, config: Self.relayed, action: action)
        tabsReduce(workspace: &plain, config: Config(), action: action)

        #expect(relayed.tabs.map(\.relay) == [nil])
        #expect(plain.tabs.map(\.relay) == [nil])
    }

    /// The window decides at its first appearance whether this Mac's tabs are the
    /// catalog's (0.6): a setting read later puts no new tab of the window's behind
    /// the per-build socket's `start`.
    @Test func settingThatChangesPutsNoNewTabOfThisMacBehindTheRelay() {
        var state = makeState(config: Config())

        workspacesReduce(state: &state, action: .config(.loaded(Self.relayed)))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .config(.loaded(Config())))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))

        // This Mac's new tabs are never behind the relay: the catalog's are the agent's.
        #expect(relays(in: state) == [nil, nil, nil, nil])
    }

    // MARK: A new workspace

    @Test func firstTabOfANewWorkspaceOnThisMacRunsItsOwnShellWhateverTheSetting() {
        var relayed = makeState(config: Self.relayed)
        var plain = makeState(config: Config())

        workspacesReduce(state: &relayed, action: .newWorkspaceDirectoryChecked(nil, of: tabID(1, 1)))
        workspacesReduce(state: &plain, action: .newWorkspaceDirectoryChecked(nil, of: tabID(1, 1)))

        #expect(relays(in: relayed) == [nil, nil, nil])
        #expect(relays(in: plain) == [nil, nil, nil])
    }

    // MARK: Tabs that come back

    private static let layout = SavedLayout(
        workspaces: [
            SavedWorkspace(id: 1, tabs: [SavedTab(number: 1), SavedTab(number: 2)], selectedTab: 1, createdTabCount: 2),
        ],
        selection: 1,
        createdCount: 1
    )

    @Test func tabsThatComeBackWithoutASessionRunTheirOwnShells() {
        var relayed = WorkspacesState()
        var plain = WorkspacesState()

        relayed.config = Self.relayed

        workspacesReduce(state: &relayed, action: .layout(.loaded(Self.layout)))
        workspacesReduce(state: &plain, action: .layout(.loaded(Self.layout)))

        #expect(relays(in: relayed) == [nil, nil])
        #expect(relays(in: plain) == [nil, nil])
    }

    @Test func sessionsOfTabsThatComeBackAreStartedTheWayTheTabsAreInTheState() {
        var relayed = WorkspacesState()
        var plain = WorkspacesState()

        relayed.config = Self.relayed

        let onRelay = workspacesReduce(state: &relayed, action: .layout(.loaded(Self.layout)))
        let direct = workspacesReduce(state: &plain, action: .layout(.loaded(Self.layout)))

        #expect(starts(in: onRelay) == [.startSession(tabID(1, 1), .direct), .startSession(tabID(1, 2), .direct)])
        #expect(starts(in: direct) == [.startSession(tabID(1, 1), .direct), .startSession(tabID(1, 2), .direct)])
    }

    /// The effects that start a session, of all the effects an action returned.
    private func starts(in effects: [WorkspacesEffect]) -> [TabsEffect] {
        effects.compactMap { effect in
            guard case .tabs(let tabs) = effect, case .startSession = tabs else {
                return nil
            }

            return tabs
        }
    }

    /// Whether a tab is on the relay, and whether it has a view, is not kept between
    /// launches: a change to either asks for no save.
    @Test func layoutIsTheSameWhateverTheRelaySays() {
        var state = makeState(config: Self.relayed)
        let layout = state.layout

        state.workspaces[0].tabs[0].relay = TabRelay(phase: .detached, viewCount: 4)

        #expect(state.layout == layout)
    }

    // MARK: A tab that moves

    @Test func tabThatMovesToAnotherWorkspaceStaysOnTheRelayAsItWas() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2], selected: 1)
        state.workspaces[1] = .sample(id: 2, tabs: [1], selected: 1)
        state.workspaces[0].tabs[1].relay = TabRelay(phase: .detached, viewCount: 3)

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 2)])))

        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(2, 1), tabID(2, 2)])
        #expect(state.workspaces[1].tabs.map(\.relay) == [nil, TabRelay(phase: .detached, viewCount: 3)])
    }

    // MARK: Asking for a fresh view, and for none

    /// The tab changes when its terminal reports the view, not when the person asks.
    @Test func reattachingAsksTheTerminalForAFreshViewAndChangesNothingYet() {
        var workspace = makeWorkspace()

        expect(.tab(tabID(1), .reattach), on: &workspace, effects: [.attachTerminal(tabID(1))])
    }

    /// That is how a tab without a view gets one again.
    @Test func reattachingADetachedTabAsksForAFreshView() {
        var workspace = makeWorkspace(TabRelay(phase: .detached, viewCount: 2))

        expect(.tab(tabID(1), .reattach), on: &workspace, effects: [.attachTerminal(tabID(1))])
    }

    @Test func detachingAsksTheTerminalToLetGoOfItsViewAndChangesNothingYet() {
        var workspace = makeWorkspace()

        expect(.tab(tabID(1), .detach), on: &workspace, effects: [.detachTerminal(tabID(1))])
    }

    @Test func detachingATabThatHasNoViewDoesNothing() {
        var workspace = makeWorkspace(TabRelay(phase: .detached, viewCount: 1))

        expect(.tab(tabID(1), .detach), on: &workspace)
    }

    @Test(arguments: [TabAction.reattach, .detach])
    func tabThatIsNotOnTheRelayHasNoViewToChange(action: TabAction) {
        var workspace = makeWorkspace()

        expect(.tab(tabID(2), action), on: &workspace)
        expect(.tab(tabID(9), action), on: &workspace)
    }

    /// What SwiftTerm found lives in the view that goes away. The keyboard is not asked
    /// for the terminal, as it is when the person closes the bar.
    @Test(arguments: [(TabAction.reattach, TabsEffect.attachTerminal(tabID(1))), (.detach, .detachTerminal(tabID(1)))])
    func findBarClosesWhenTheViewIsAboutToGo(action: TabAction, effect: TabsEffect) {
        var workspace = makeWorkspace()

        workspace.tabs[0].search = TabSearch(text: "error")

        expect(.tab(tabID(1), action), on: &workspace, effects: [.search(.clear, in: tabID(1)), effect]) {
            $0.tabs[0].search = nil
        }
    }

    /// A find bar that was opened after the person asked searched the view that went.
    @Test(arguments: [TerminalEvent.attached(title: nil, status: nil), .detached])
    func findBarThatWasOpenedMeanwhileClosesWhenTheViewGoes(event: TerminalEvent) {
        var workspace = makeWorkspace()

        workspace.tabs[0].search = TabSearch(text: "error")

        let effects = tabsReduce(workspace: &workspace, config: Config(), action: .terminal(tabID(1), event)).effects

        #expect(workspace.tabs[0].search == nil)
        #expect(effects == [.search(.clear, in: tabID(1))])
    }

    /// SwiftTerm searches in the terminal view, and the tab has none.
    @Test(arguments: [SearchAction.start, .useSelection, .selectionRead("error"), .textChanged("error")])
    func detachedTabOpensNoFindBar(action: SearchAction) {
        var workspace = makeWorkspace(TabRelay(phase: .detached, viewCount: 1))

        expect(.search(action, in: tabID(1)), on: &workspace)
    }

    @Test func attachedTabOnTheRelayOpensItsFindBarAsAnyTabDoes() {
        var workspace = makeWorkspace()

        expect(.search(.start, in: tabID(1)), on: &workspace) {
            $0.tabs[0].search = TabSearch()
        }
    }

    // MARK: What the session reports

    /// Workspace 1 with tab 1 on the relay and tab 2 not.
    private func makeWorkspace(_ relay: TabRelay = TabRelay()) -> Workspace {
        var workspace = Workspace.sample(tabs: [1, 2], selected: 1)

        workspace.tabs[0].relay = relay

        return workspace
    }

    @Test func freshViewIsCountedAndTheTabIsAttached() {
        var workspace = makeWorkspace(TabRelay(phase: .detached, viewCount: 2))

        expect(.terminal(tabID(1), .attached(title: nil, status: nil)), on: &workspace) {
            $0.tabs[0].relay = TabRelay(phase: .attached, viewCount: 3)
        }
    }

    /// A tab that had a view gets a fresh one in its place.
    @Test func freshViewIsCountedAlsoForATabThatHadOne() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .attached(title: nil, status: nil)), on: &workspace) {
            $0.tabs[0].relay = TabRelay(phase: .attached, viewCount: 2)
        }
    }

    @Test func tabWithoutAViewIsDetached() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .detached), on: &workspace) {
            $0.tabs[0].relay = TabRelay(phase: .detached, viewCount: 1)
        }
    }

    @Test(arguments: [TerminalEvent.attached(title: nil, status: nil), .detached])
    func tabThatIsNotOnTheRelayRecordsNothingAboutAView(event: TerminalEvent) {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(2), event), on: &workspace)
    }

    /// What a tab's terminal has for a view is not kept between launches, so it asks
    /// for no save.
    @Test(arguments: [TerminalEvent.attached(title: nil, status: nil), .detached])
    func viewThatComesOrGoesAsksForNoSave(event: TerminalEvent) {
        var state = makeState(config: Self.relayed)

        state.workspaces[0].tabs[0].relay = TabRelay()
        state.layoutPhase = .loaded

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1), event), in: 1))

        #expect(effects.isEmpty)
    }

    // MARK: A session that is gone

    private static let losses: [SessionLoss] = [
        .sessionEnded, .unreachable, .protocolError, .replaced, .olderVersion, .otherVersion, .couldNotStart(.missingExecutable),
        .connectionLost, .noAnswer, .couldNotReach(.hostNotReached(reason: "ssh: no route to host")),
    ]

    /// A session that may still run and that the tab cannot speak to is the one
    /// closing the tab has ended by other means, and the one that ends with an app
    /// that keeps no layout. One on another machine that is out of reach is such a
    /// session. One that is gone, or another Zutto's, is not.
    @Test(arguments: [
        (SessionLoss.protocolError, true),
        (.otherVersion, true),
        (.connectionLost, true),
        (.noAnswer, true),
        (.couldNotReach(.hostNotReached(reason: "")), true),
        (.couldNotReach(.agentMissing(.linux)), true),
        (.couldNotStart(.hostNotReached(reason: "")), false),
        (.couldNotStart(.agentTooOld(.linux)), false),
        (.sessionEnded, false),
        (.unreachable, false),
        (.replaced, false),
    ])
    func lostTabNamesTheSessionThatOnlyOtherMeansCanEnd(loss: SessionLoss, names: Bool) {
        let session = SessionID(build: .tests, uuid: UUID())
        let relay = TabRelay(session: session, phase: .lost(loss))

        #expect(relay.sessionOnlyItsProcessCanEnd == (names ? session : nil))
        #expect(relay.sessionNobodyWouldFindAgain == (names ? session : nil))
    }

    /// A tab that has a view keeps it: the view has said what happened by then.
    @Test(arguments: losses)
    func tabThatLosesItsSessionSaysSoInTheStateAndKeepsItsView(loss: SessionLoss) {
        var workspace = makeWorkspace(TabRelay(phase: .attached, viewCount: 2))

        expect(.terminal(tabID(1), .sessionLost(loss)), on: &workspace) {
            $0.tabs[0].relay = TabRelay(phase: .lost(loss), viewCount: 2)
        }
    }

    /// A detached tab has nowhere to say it, and asks for a view: no session is
    /// there to paint one, and the tab's shell hands the view over as it is.
    @Test func detachedTabThatLosesItsSessionAsksForAViewToSayItIn() {
        var workspace = makeWorkspace(TabRelay(phase: .detached, viewCount: 2))

        expect(.terminal(tabID(1), .sessionLost(.sessionEnded)), on: &workspace, effects: [.attachTerminal(tabID(1))]) {
            $0.tabs[0].relay = TabRelay(phase: .lost(.sessionEnded), viewCount: 2)
        }
    }

    /// The view a lost tab gets is counted, so that the window reads the tab's
    /// terminal again, and the tab stays lost.
    @Test func viewOfATabThatLostItsSessionIsCountedAndTheTabStaysLost() {
        var workspace = makeWorkspace(TabRelay(phase: .lost(.sessionEnded), viewCount: 2))

        expect(.terminal(tabID(1), .attached(title: nil, status: nil)), on: &workspace) {
            $0.tabs[0].relay = TabRelay(phase: .lost(.sessionEnded), viewCount: 3)
        }
    }

    @Test func tabThatLostItsSessionIsNotDetachedByALateReport() {
        var workspace = makeWorkspace(TabRelay(phase: .lost(.replaced), viewCount: 2))

        expect(.terminal(tabID(1), .detached), on: &workspace)
    }

    /// Nothing more comes to find in a session that is gone.
    @Test func findBarClosesWhenTheSessionIsLost() {
        var workspace = makeWorkspace()

        workspace.tabs[0].search = TabSearch(text: "error")

        expect(.terminal(tabID(1), .sessionLost(.sessionEnded)), on: &workspace, effects: [.search(.clear, in: tabID(1))]) {
            $0.tabs[0].search = nil
            $0.tabs[0].relay = TabRelay(phase: .lost(.sessionEnded), viewCount: 1)
        }
    }

    /// Nobody is there to ask for a view, or to give one up to.
    @Test(arguments: [TabAction.reattach, .detach])
    func tabThatLostItsSessionHasNoViewToChange(action: TabAction) {
        var workspace = makeWorkspace(TabRelay(phase: .lost(.replaced), viewCount: 2))

        expect(.tab(tabID(1), action), on: &workspace)
    }

    /// The view of a lost tab says what happened, and can be searched.
    @Test func tabThatLostItsSessionOpensItsFindBar() {
        var workspace = makeWorkspace(TabRelay(phase: .lost(.sessionEnded), viewCount: 2))

        expect(.search(.start, in: tabID(1)), on: &workspace) {
            $0.tabs[0].search = TabSearch()
        }
    }

    @Test func tabThatIsNotOnTheRelayRecordsNoLoss() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(2), .sessionLost(.sessionEnded)), on: &workspace)
    }

    /// That a session is gone is not kept between launches, so it asks for no save.
    @Test func lostSessionAsksForNoSave() {
        var state = makeState(config: Self.relayed)

        state.workspaces[0].tabs[0].relay = TabRelay()
        state.layoutPhase = .loaded

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1), .sessionLost(.sessionEnded)), in: 1))

        #expect(effects.isEmpty)
        #expect(state.workspaces[0].tabs[0].relay?.phase == .lost(.sessionEnded))
    }

    @Test func phaseSaysWhetherTheTabHasAViewAndWhetherItsSessionIsThere() {
        #expect(TabRelayPhase.attached.hasView && TabRelayPhase.attached.isConnected)
        #expect(!TabRelayPhase.detached.hasView && TabRelayPhase.detached.isConnected)
        #expect(TabRelayPhase.lost(.sessionEnded).hasView && !TabRelayPhase.lost(.sessionEnded).isConnected)
        #expect(!TabRelayPhase.rejoining.hasView && !TabRelayPhase.rejoining.isConnected)
    }

    // MARK: The selected tab

    /// What the pane of a workspace's selected tab shows, as the window takes it.
    private func content(of workspace: Workspace) -> PaneContent? {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [workspace]
        state.selection = workspace.id

        return state.shownPanes?.panes.first?.content
    }

    @Test func selectedTabIsDetachedOnlyWhileItIsOnTheRelayWithoutAView() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        workspace.tabs[1].relay = TabRelay()
        workspace.tabs[2].relay = TabRelay(phase: .detached)

        #expect(content(of: workspace) == .terminal)

        workspace.selectedTab = tabID(2)

        #expect(content(of: workspace) == .terminal)

        workspace.selectedTab = tabID(3)

        #expect(content(of: workspace) == .detached)

        workspace.selectedTab = nil

        #expect(content(of: workspace) == nil)
    }

    /// A tab whose session is gone has a view, which says so, and a tab that is
    /// coming back from the last launch shows its background until it is painted.
    @Test(arguments: [TabRelayPhase.lost(.sessionEnded), .rejoining, .attached])
    func selectedTabInAnotherPhaseShowsNoNote(phase: TabRelayPhase) {
        var workspace = Workspace.sample(tabs: [1], selected: 1)

        workspace.tabs[0].relay = TabRelay(phase: phase)

        #expect(content(of: workspace) == .terminal)
    }
}
