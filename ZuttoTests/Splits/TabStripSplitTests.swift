//
//  TabStripSplitTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto
@testable import ZuttoRelay

/// A split as the strip shows it: one entry, numbered as one, its two panes side by
/// side in two shares of width, or for more the active pane's label after an icon of
/// the split's kind and the most urgent dot of all its panes.
struct TabStripSplitTests {
    /// In the layout's order; never focused yet, the first pane in that order is the
    /// active one, not the entry's earliest tab.
    @Test func twoPanesAreOnePairOfTwoShares() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3, splits: [[2, 1]])

        workspace.tabs[0].name = "left"
        workspace.tabs[1].name = "right"

        let entries = workspace.tabStripEntries(keybindings: Keybindings())

        #expect(entries.map(\.id) == [tabID(1, 1), tabID(1, 3)])
        #expect(entries.map(\.shortcutHint) == ["⌘1", "⌘2"])
        #expect(entries[0].shares == 2)
        #expect(entries[0].content == .pair(
            TabStripPane(label: "right", isFallbackLabel: false, signal: nil, isActive: true),
            TabStripPane(label: "left", isFallbackLabel: false, signal: nil, isActive: false)
        ))
        #expect(!entries[0].isSelected)
        #expect(entries[1].isSelected)
    }

    /// The pane focused last is the active one, and the entry is selected while the
    /// focus is in it.
    @Test func theFocusedPaneIsTheActiveOne() {
        let workspace = Workspace.sample(tabs: [1, 2], selected: 2, splits: [[1, 2]])
        let entry = workspace.tabStripEntries().first

        #expect(entry?.isSelected == true)

        guard case .pair(let first, let second) = entry?.content else {
            Issue.record("expected a pair, got \(String(describing: entry?.content))")

            return
        }

        #expect(!first.isActive)
        #expect(second.isActive)
    }

    @Test func threePanesShowTheActiveOneAfterTheIconOfTheSplitsKind() {
        var workspace = Workspace.sample(tabs: [1, 2, 3], selected: 3, splits: [[1, 2, 3]])

        workspace.tabs[0].status = .claudeCode(.blocked)
        workspace.tabs[2].name = "focused"

        let entry = workspace.tabStripEntries().first

        #expect(entry?.content == .split(sideBySide: false, panes: 3))
        #expect(entry?.shares == 1)
        #expect(entry?.label == "focused")
        #expect(entry?.signal == .needsInput)
    }
}
