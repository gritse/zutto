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
