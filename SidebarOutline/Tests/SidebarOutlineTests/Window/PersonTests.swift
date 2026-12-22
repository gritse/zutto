//
//  PersonTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// What the outline says of a person's clicks, and that it says nothing of its own changes.
struct PersonTests {
    @Test func aRowThePersonSelectsIsWritten() {
        let shown = ShownOutline(["a", "b"], selection: "a")

        shown.click("b")
        #expect(shown.said == ["selected b"])

        shown.show()
        #expect(shown.said == ["selected b"])
        #expect(shown.selectedRow == "b")
    }

    @Test func aSelectionFromOutsideIsShownAndNotSaid() {
        let shown = ShownOutline(["a", "b"], selection: "a")

        shown.show(["a", "b"], selection: "b")
        #expect(shown.selectedRow == "b")
        #expect(shown.said.isEmpty)
    }

    @Test func foldersAndHeadersAreNotSelected() {
        let shown = ShownOutline([.group("mac", ["w", "A" + ["a"]])], selection: "w")

        #expect(!shown.coordinator.outlineView(shown.outline, shouldSelectItem: shown.coordinator.box("A") as Any))
        #expect(!shown.coordinator.outlineView(shown.outline, shouldSelectItem: shown.coordinator.box("mac") as Any))
    }

    @Test func theSelectedItemStaysSelectedWhileItsFolderIsCollapsed() {
        let shown = ShownOutline(["w", "A" + ["a"]], selection: "a")

        shown.outline.collapseItem(shown.coordinator.box("A"))
        shown.show()
        #expect(shown.said == ["collapsed A"])
        #expect(shown.selectedRow == nil)

        shown.outline.expandItem(shown.coordinator.box("A"))
        shown.show()
        #expect(shown.said == ["collapsed A", "expanded A"])
        #expect(shown.selectedRow == "a")
    }

    /// AppKit collapses what is expanded in an item with it, and expands it again with it.
    @Test func whatIsInACollapsedItemKeepsItsState() {
        let outline: [Outline] = [.group("mac", ["A" + ["a"], "N" + ["N1" - ["n1"], "N2" + ["n2"]]])]
        let shown = ShownOutline(outline)
        let rows = shown.rows

        shown.outline.collapseItem(shown.coordinator.box("mac"))
        #expect(shown.said == ["collapsed mac"])
        #expect(shown.nodes[0].children.filter(\.isExpanded).map(\.item.id) == ["A", "N"])

        shown.show()
        shown.outline.expandItem(shown.coordinator.box("mac"))
        #expect(shown.said == ["collapsed mac", "expanded mac"])

        shown.show()
        #expect(shown.rows == rows)
    }

    @Test func foldingFromOutsideIsNotSaid() {
        let shown = ShownOutline(["A" + ["a", "B" + ["b"]]])

        shown.show(["A" - ["a", "B" + ["b"]]])
        #expect(shown.rows == ["0 A"])

        shown.show(["A" + ["a", "B" - ["b"]]])
        #expect(shown.rows == ["0 A", "1 a", "1 B"])
        #expect(shown.said.isEmpty)
    }

    /// The owner of the state has the last word.
    @Test func aFoldingThatIsNotTakenIsUndone() {
        let shown = ShownOutline(["A" + ["a"]])

        shown.outline.collapseItem(shown.coordinator.box("A"))
        shown.show(["A" + ["a"]])
        #expect(shown.rows == ["0 A", "1 a"])
    }
}
