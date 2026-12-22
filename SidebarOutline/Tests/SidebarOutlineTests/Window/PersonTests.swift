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

    /// AppKit asks which rows a click may select: none for a click with ⌘ on the selected
    /// one, which would take the highlight off an item that is still the selected one.
    @Test func aClickLeavesTheSelectionWhereItSelectsNothing() {
        let shown = ShownOutline([.group("mac", ["w", "A" + ["a"]])], selection: "w")
        let selected: IndexSet = [shown.row("w")]

        func answer(_ rows: IndexSet) -> IndexSet? {
            shown.outline.delegate?.outlineView?(shown.outline, selectionIndexesForProposedSelection: rows)
        }

        #expect(answer([]) == selected)
        #expect(answer([shown.row("A")]) == selected)
        #expect(answer([shown.row("mac")]) == selected)
        #expect(answer([shown.row("a")]) == [shown.row("a")])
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

    /// AppKit remembers what was expanded in a collapsed item, and expands it again with it.
    @Test func whatWasCollapsedFromOutsideInACollapsedItemStaysCollapsed() {
        let shown = ShownOutline([.group("mac", ["A" + ["a"], "w"])])

        shown.outline.collapseItem(shown.coordinator.box("mac"))
        shown.show([.group("mac", ["A" - ["a"], "w"], isExpanded: false)])
        shown.outline.expandItem(shown.coordinator.box("mac"))

        #expect(shown.said == ["collapsed mac", "expanded mac"])

        shown.show()
        #expect(shown.rows == ["0 mac", "1 A", "1 w"])
    }

    @Test func everyFoldingIsSaidAlsoBeforeTheNextNodesCome() {
        let shown = ShownOutline(["A" + ["a"], "B" + ["b"]])

        shown.outline.collapseItem(shown.coordinator.box("A"))
        shown.outline.collapseItem(shown.coordinator.box("B"))
        shown.outline.expandItem(shown.coordinator.box("A"))
        #expect(shown.said == ["collapsed A", "collapsed B", "expanded A"])
    }

    /// The next nodes may be long in coming, as during a drag.
    @Test func whatIsInAnExpandedItemIsSaidAlsoBeforeTheNextNodesCome() async throws {
        let shown = ShownOutline([.group("mac", ["A" - ["a"]], isExpanded: false)])

        shown.outline.expandItem(shown.coordinator.box("mac"))
        try await wait { shown.coordinator.folding == nil }
        shown.outline.expandItem(shown.coordinator.box("A"))

        #expect(shown.said == ["expanded mac", "expanded A"])
        #expect(shown.coordinator.tree.isExpanded("A"))
    }

    /// As a click with ⌥ on an arrow does.
    @Test func anItemIsFoldedWithEverythingInIt() {
        let shown = ShownOutline([.group("mac", ["A" + ["a"], "C" - ["c"]])])

        shown.outline.collapseItem(shown.coordinator.box("mac"), collapseChildren: true)
        #expect(shown.said == ["collapsed A", "collapsed mac"])

        shown.show()
        shown.outline.expandItem(shown.coordinator.box("mac"), expandChildren: true)
        #expect(shown.said.dropFirst(2) == ["expanded mac", "expanded A", "expanded C"])

        shown.show()
        #expect(shown.rows == ["0 mac", "1 A", "2 a", "1 C", "2 c"])
    }

    /// Also after a drag.
    @Test func theKeyboardIsRefused() {
        let shown = ShownOutline(["w1", "A" + ["a1"], "w2"])
        let drag = shown.drag("w1")

        #expect(!shown.outline.acceptsFirstResponder)

        shown.hover(drag, x: 100, y: shown.below("a1"))
        shown.drop(drag)
        shown.click("w2")
        shown.window.selectNextKeyView(nil)
        #expect(!shown.outline.acceptsFirstResponder)
        #expect(shown.window.firstResponder !== shown.outline)
    }
}
