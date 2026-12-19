//
//  SplitCommandsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The commands of splits: when they are enabled, their keys and titles, and the
/// commands of tabs, which go by the strip's entries.
struct SplitCommandsTests {
    private typealias S = CatalogWindowSamples

    /// This Mac's catalog, `ready`, whose workspace has this many sessions in one split.
    private static func split(panes: Int) -> WorkspacesState {
        var catalog = CatalogSamples.catalog(revision: 3)
        let ids = (1...panes).map { String(format: "8F3A1C02-77E4-4B19-9A2B-%012d", $0) }

        catalog.sessions = ids.map { id in
            var session = CatalogSamples.session

            session.id = id
            session.socket = CatalogSamples.socketFolder + "/" + id
            session.claude = nil

            return session
        }

        catalog.splits = [CatalogSplit(id: "5C0D1E2F-3A4B-4C5D-8E6F-7A8B9C0D1E2F", layout: .sample(ids))]

        return S.mirrored(catalog)
    }

    @Test func aCatalogsTabSplitsOnceItsAgentAnswersAndUpToEightPanes() {
        #expect(S.mirrored().canSplit)
        #expect(Self.split(panes: 7).canSplit)
        #expect(!Self.split(panes: 8).canSplit)
        #expect(!S.connected().canSplit)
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

    /// One tab of two panes is one entry: there is no next tab to go to, and ⌘2 has
    /// nothing; the strip is hidden as for one tab, when the settings hide it then.
    @Test func theTabCommandsGoByEntries() {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1, 2], selected: 1, splits: [[1, 2]])]
        state.selection = 1

        #expect(!AppCommand.nextTab.isEnabled(in: state))
        #expect(!AppCommand.previousTab.isEnabled(in: state))
        #expect(AppCommand.goToTab(1).isEnabled(in: state))
        #expect(!AppCommand.goToTab(2).isEnabled(in: state))
        #expect(AppCommand.lastTab.isEnabled(in: state))
        #expect(AppCommand.goToSplit(.next).isEnabled(in: state))

        state.config = Config(values: ["window-show-tab-bar": ["auto"]])

        #expect(!state.showsTabStrip)
    }

    @Test func closeTabReadsClosePaneInASplit() {
        var state = WorkspacesState.sample(ids: [], selection: nil)

        state.workspaces = [.sample(tabs: [1, 2, 3], selected: 1, splits: [[1, 2]])]
        state.selection = 1

        #expect(state.closesAPane)
        #expect(AppCommand.closeTab.title(closesAPane: true) == "Close Pane")
        #expect(AppCommand.closeTab.title(closesAPane: false) == AppCommand.closeTab.title)
        #expect(AppCommand.newTab.title(closesAPane: true) == AppCommand.newTab.title)

        state.workspaces[0].selectedTab = tabID(1, 3)

        #expect(!state.closesAPane)
    }

    /// The four sides of Select Pane go by where the panes are, and are greyed out
    /// where no pane is on that side.
    @Test func selectingAPaneBySide() {
        var state = S.mirrored(S.sessions(3, splits: [[1, 2]]))

        #expect(AppCommand.goToSplit(.right).isEnabled(in: state))
        #expect(!AppCommand.goToSplit(.left).isEnabled(in: state))
        #expect(!AppCommand.goToSplit(.up).isEnabled(in: state))

        let action = AppCommand.goToSplit(.right).action(in: state)

        if let action {
            workspacesReduce(state: &state, action: action)
        }

        #expect(state.focusedTab == tabID(1, 2))
    }

    /// Move Pane, To New Tab and Unsplit All act on the focused pane, and are greyed
    /// out where they would change nothing, and without a catalog.
    @Test func arrangingCommandsActOnTheFocusedPane() {
        let state = S.mirrored(S.sessions(3, splits: [[1, 2]]))

        #expect(AppCommand.movePane(.right).isEnabled(in: state))
        #expect(!AppCommand.movePane(.left).isEnabled(in: state))
        #expect(AppCommand.movePane(.down).isEnabled(in: state))
        #expect(AppCommand.movePaneToNewTab.isEnabled(in: state))
        #expect(AppCommand.unsplitAll.isEnabled(in: state))
        #expect(AppCommand.unsplitAll.action(in: state) == .tabs(.tab(tabID(1, 1), .unsplitAll), in: 1))

        var noCatalog = WorkspacesState.sample(ids: [], selection: nil)

        noCatalog.workspaces = [.sample(tabs: [1, 2], selected: 1)]
        noCatalog.selection = 1

        #expect(!AppCommand.movePane(.down).isEnabled(in: noCatalog))
        #expect(!AppCommand.unsplitAll.isEnabled(in: noCatalog))
        #expect(noCatalog.paneMenu(for: tabID(1, 1)) == .none)
        #expect(noCatalog.tabStrip?.first?.offersArranging == false)
    }

    /// A pane's menu says what each of its items can do.
    @Test func thePaneMenuSaysWhatChangesSomething() {
        let state = S.mirrored(S.sessions(3, splits: [[1, 2]]))

        #expect(state.paneMenu(for: tabID(1, 2)) == PaneMenu(splits: true, moves: [.left, .up, .down], movesToNewTab: true, isInASplit: true))
        #expect(state.paneMenu(for: tabID(1, 3)) == PaneMenu(splits: true, moves: [], movesToNewTab: false, isInASplit: false))
        #expect(state.shownPanes?.panes.first?.menu == state.paneMenu(for: tabID(1, 1)))
    }

    @Test func theArrangingActionsAreBindable() {
        #expect(AppCommand(configName: "goto_split:left") == .goToSplit(.left))
        #expect(AppCommand(configName: "goto_split:down") == .goToSplit(.down))
        #expect(AppCommand(configName: "move_pane:up") == .movePane(.up))
        #expect(AppCommand(configName: "move_pane_to_new_tab") == .movePaneToNewTab)
        #expect(AppCommand(configName: "unsplit_all") == .unsplitAll)
        #expect(Keybindings()[.goToSplit(.left)] == nil)
        #expect(Keybindings()[.movePane(.left)] == nil)
    }

    @Test func theSplitKeysAreGhosttys() {
        let keys = Keybindings()

        #expect(keys[.newSplit(.right)]?.symbols == "⌘D")
        #expect(keys[.newSplit(.down)]?.symbols == "⇧⌘D")
        #expect(keys[.goToSplit(.previous)]?.symbols == "⌘[")
        #expect(keys[.goToSplit(.next)]?.symbols == "⌘]")
        #expect(keys.unreadable.isEmpty)
        #expect(AppCommand(configName: "goto_split:next") == .goToSplit(.next))
        #expect(AppCommand(configName: "new_split:left") == .newSplit(.left))
        #expect(AppCommand(configName: "new_split:up") == .newSplit(.up))
    }
}
