//
//  WorkspaceSplitsTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// A workspace's tabs as its splits group them: the strip's entries, where each
/// stands, the pane of an entry that takes the focus, and the panes on screen.
struct WorkspaceSplitsTests {
    @Test func aSplitIsOneEntryWhereItsEarliestTabStands() {
        let workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 1, splits: [[4, 2]])

        #expect(workspace.entries == [
            TabEntry(id: tabID(1, 1), panes: [tabID(1, 1)]),
            TabEntry(id: tabID(1, 2), panes: [tabID(1, 4), tabID(1, 2)]),
            TabEntry(id: tabID(1, 3), panes: [tabID(1, 3)]),
        ])
    }

    @Test func aSplitWithOnePaneHereIsNoSplit() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 1, splits: [[1, 2]])

        workspace.tabs.removeAll { $0.id == tabID(1, 2) }

        #expect(workspace.entries.map(\.panes) == [[tabID(1, 1)], [tabID(1, 3)]])
        #expect(Workspace.shownSplits(workspace.splits, among: workspace.tabs).isEmpty)
    }

    /// The focused pane, else the one focused last in the entry, else its first.
    @Test func anEntrysActivePaneIsTheOneFocusedLast() {
        var workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 1, splits: [[2, 3, 4]])
        let entry = workspace.entries[1]

        #expect(workspace.activePane(of: entry) == tabID(1, 2))

        workspace.recentTabs.note(tabID(1, 4)) { _ in true }
        workspace.recentTabs.note(tabID(1, 1)) { _ in true }

        #expect(workspace.activePane(of: entry) == tabID(1, 4))

        workspace.selectedTab = tabID(1, 3)

        #expect(workspace.activePane(of: entry) == tabID(1, 3))
        #expect(workspace.shownTabs == [tabID(1, 2), tabID(1, 3), tabID(1, 4)])
    }

    /// An entry none of whose panes was focused yet gives the focus to its first pane
    /// in the layout's order, which need not be its earliest tab.
    @Test func anEntryNeverFocusedGivesTheFocusToItsFirstPane() {
        let workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 1, splits: [[4, 2, 3]])
        let entry = workspace.entries[1]

        #expect(entry.id == tabID(1, 2))
        #expect(workspace.activePane(of: entry) == tabID(1, 4))
    }

    /// A pane that goes leaves the focus to another pane of its split first.
    @Test func theSplitsOtherPanesComeFirstWhenAPaneGoes() {
        var workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 3, splits: [[2, 3, 4]])

        workspace.recentTabs.note(tabID(1, 4)) { _ in true }
        workspace.recentTabs.note(tabID(1, 1)) { _ in true }

        #expect(workspace.recentTabs(goingFrom: tabID(1, 3)) == [tabID(1, 4), tabID(1, 2), tabID(1, 1)])
        #expect(workspace.recentTabs(goingFrom: tabID(1, 1)) == workspace.recentTabs.ids)
    }

    @Test func closingTheTabsAroundAnEntryKeepsTheWholeEntry() {
        let workspace = Workspace.sample(tabs: [1, 2, 3, 4], selected: 2, splits: [[2, 3]])

        #expect(workspace.tabs(otherThanEntryOf: tabID(1, 3)) == [tabID(1, 1), tabID(1, 4)])
        #expect(workspace.tabs(afterEntryOf: tabID(1, 2)) == [tabID(1, 4)])
        #expect(!workspace.canCloseTabs(after: tabID(1, 4)))
    }
}
