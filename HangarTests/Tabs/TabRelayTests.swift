//
//  TabRelayTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// Which tabs the state records as on the relay: the ones that were opened while the
/// settings said so, however they were opened.
struct TabRelayTests {
    private static let relayed = Config(values: ["experimental-relay": ["true"]])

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

        #expect(workspace.tabs.map(\.relay) == [nil, TabRelay(isDetached: false, viewCount: 1)])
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

    @Test(arguments: [TabsAction.newTab, .newTabDirectoryChecked("/tmp")])
    func newTabFollowsTheSetting(action: TabsAction) {
        var relayed = Workspace.sample()
        var plain = Workspace.sample()

        tabsReduce(workspace: &relayed, config: Self.relayed, action: action)
        tabsReduce(workspace: &plain, config: Config(), action: action)

        #expect(relayed.tabs.map(\.relay) == [TabRelay()])
        #expect(plain.tabs.map(\.relay) == [nil])
    }

    /// A tab keeps the way it was opened with: the setting is read for each new tab.
    @Test func settingThatChangesLeavesTheTabsThatAreOpen() {
        var state = makeState(config: Config())

        workspacesReduce(state: &state, action: .config(.loaded(Self.relayed)))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))
        workspacesReduce(state: &state, action: .config(.loaded(Config())))
        workspacesReduce(state: &state, action: .tabs(.newTabDirectoryChecked(nil), in: 1))

        #expect(relays(in: state) == [nil, nil, TabRelay(), nil])
    }

    // MARK: A new workspace

    @Test func firstTabOfANewWorkspaceFollowsTheSetting() {
        var relayed = makeState(config: Self.relayed)
        var plain = makeState(config: Config())

        workspacesReduce(state: &relayed, action: .addWorkspace)
        workspacesReduce(state: &plain, action: .addWorkspace)

        #expect(relays(in: relayed) == [nil, nil, TabRelay()])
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

    @Test func tabsThatComeBackFollowTheSettingAsItIsNow() {
        var relayed = WorkspacesState()
        var plain = WorkspacesState()

        relayed.config = Self.relayed

        workspacesReduce(state: &relayed, action: .layout(.loaded(Self.layout)))
        workspacesReduce(state: &plain, action: .layout(.loaded(Self.layout)))

        #expect(relays(in: relayed) == [TabRelay(), TabRelay()])
        #expect(relays(in: plain) == [nil, nil])
    }

    @Test func sessionsOfTabsThatComeBackAreStartedTheWayTheTabsAreInTheState() {
        var relayed = WorkspacesState()
        var plain = WorkspacesState()

        relayed.config = Self.relayed

        let onRelay = workspacesReduce(state: &relayed, action: .layout(.loaded(Self.layout)))
        let direct = workspacesReduce(state: &plain, action: .layout(.loaded(Self.layout)))

        #expect(starts(in: onRelay) == [.startSession(tabID(1, 1), .relayed), .startSession(tabID(1, 2), .relayed)])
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

        state.workspaces[0].tabs[0].relay = TabRelay(isDetached: true, viewCount: 4)

        #expect(state.layout == layout)
    }

    // MARK: A tab that moves

    @Test func tabThatMovesToAnotherWorkspaceStaysOnTheRelayAsItWas() {
        var state = WorkspacesState.sample(ids: [1, 2], selection: 1)

        state.workspaces[0] = .sample(id: 1, tabs: [1, 2], selected: 1)
        state.workspaces[1] = .sample(id: 2, tabs: [1], selected: 1)
        state.workspaces[0].tabs[1].relay = TabRelay(isDetached: true, viewCount: 3)

        workspacesReduce(state: &state, action: .workspace(2, .tabsDropped([tabID(1, 2)])))

        #expect(state.workspaces[1].tabs.map(\.id) == [tabID(2, 1), tabID(2, 2)])
        #expect(state.workspaces[1].tabs.map(\.relay) == [nil, TabRelay(isDetached: true, viewCount: 3)])
    }

    // MARK: Asking for a fresh view, and for none

    /// The tab changes when its terminal reports the view, not when the person asks.
    @Test func reattachingAsksTheTerminalForAFreshViewAndChangesNothingYet() {
        var workspace = makeWorkspace()

        expect(.tab(tabID(1), .reattach), on: &workspace, effects: [.attachTerminal(tabID(1))])
    }

    /// That is how a tab without a view gets one again.
    @Test func reattachingADetachedTabAsksForAFreshView() {
        var workspace = makeWorkspace(TabRelay(isDetached: true, viewCount: 2))

        expect(.tab(tabID(1), .reattach), on: &workspace, effects: [.attachTerminal(tabID(1))])
    }

    @Test func detachingAsksTheTerminalToLetGoOfItsViewAndChangesNothingYet() {
        var workspace = makeWorkspace()

        expect(.tab(tabID(1), .detach), on: &workspace, effects: [.detachTerminal(tabID(1))])
    }

    @Test func detachingATabThatHasNoViewDoesNothing() {
        var workspace = makeWorkspace(TabRelay(isDetached: true, viewCount: 1))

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
    @Test(arguments: [TerminalEvent.attached, .detached])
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
        var workspace = makeWorkspace(TabRelay(isDetached: true, viewCount: 1))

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
        var workspace = makeWorkspace(TabRelay(isDetached: true, viewCount: 2))

        expect(.terminal(tabID(1), .attached), on: &workspace) {
            $0.tabs[0].relay = TabRelay(isDetached: false, viewCount: 3)
        }
    }

    /// A tab that had a view gets a fresh one in its place.
    @Test func freshViewIsCountedAlsoForATabThatHadOne() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .attached), on: &workspace) {
            $0.tabs[0].relay = TabRelay(isDetached: false, viewCount: 2)
        }
    }

    @Test func tabWithoutAViewIsDetached() {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(1), .detached), on: &workspace) {
            $0.tabs[0].relay = TabRelay(isDetached: true, viewCount: 1)
        }
    }

    @Test(arguments: [TerminalEvent.attached, .detached])
    func tabThatIsNotOnTheRelayRecordsNothingAboutAView(event: TerminalEvent) {
        var workspace = makeWorkspace()

        expect(.terminal(tabID(2), event), on: &workspace)
    }

    /// What a tab's terminal has for a view is not kept between launches, so it asks
    /// for no save.
    @Test(arguments: [TerminalEvent.attached, .detached])
    func viewThatComesOrGoesAsksForNoSave(event: TerminalEvent) {
        var state = makeState(config: Self.relayed)

        state.workspaces[0].tabs[0].relay = TabRelay()
        state.layoutPhase = .loaded

        let effects = workspacesReduce(state: &state, action: .tabs(.terminal(tabID(1), event), in: 1))

        #expect(effects.isEmpty)
    }

    // MARK: The selected tab

    @Test func selectedTabIsDetachedOnlyWhileItIsOnTheRelayWithoutAView() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1)

        workspace.tabs[1].relay = TabRelay()
        workspace.tabs[2].relay = TabRelay(isDetached: true)

        #expect(!workspace.isSelectedTabDetached)

        workspace.selectedTab = tabID(2)

        #expect(!workspace.isSelectedTabDetached)

        workspace.selectedTab = tabID(3)

        #expect(workspace.isSelectedTabDetached)

        workspace.selectedTab = nil

        #expect(!workspace.isSelectedTabDetached)
    }
}
