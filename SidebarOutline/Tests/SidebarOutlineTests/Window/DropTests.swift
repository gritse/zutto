//
//  DropTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// Drags without a mouse: AppKit finds the places itself, from points in the outline.
struct DropTests {
    private static let mixed: [Outline] = [
        .group("mac", [
            "w1",
            "A" + ["a1", "a2"],
            "C" - ["c1"],
            "w2",
            "E" + [],
            "w3",
            "N" + ["N1" - ["n1"], "N2" + [], "n2"],
        ]),
        .group("bare", []),
    ]

    @Test func aRowBetweenTwoOthers() {
        let shown = ShownOutline(Self.mixed)
        let drag = shown.drag("w1")

        #expect(shown.hover(drag, x: 100, y: shown.below("a1")) == .move)
        #expect(shown.drop(drag))
        #expect(shown.rows.prefix(5) == ["0 mac", "1 A", "2 a1", "2 w1", "2 a2"])
    }

    @Test func belowAFoldersLastRowTheLevelFollowsThePointer() {
        let shown = ShownOutline(Self.mixed)
        let drag = shown.drag("w1")

        shown.hover(drag, x: 100, y: shown.below("a2"))
        #expect(shown.coordinator.target == .between(parent: "A", before: nil))

        shown.hover(drag, x: 15, y: shown.below("a2"))
        #expect(shown.coordinator.target == .between(parent: "mac", before: "C"))
    }

    /// A drag that rests on a collapsed item opens it where it may land in it.
    @Test func aDragOpensOnlyWhatItMayLandIn() throws {
        let shown = ShownOutline(Self.mixed)
        let folder = try #require(shown.outline.item(atRow: shown.row("C")))

        #expect(shown.coordinator.canOpen(folder))

        _ = shown.drag("w1")
        #expect(shown.coordinator.canOpen(folder))

        shown.rule = { _, _ in nil }
        #expect(!shown.coordinator.canOpen(folder))
    }

    /// Every row dropped at every place of the outline, at every level: SwiftUI's list
    /// crashed the app at some of them, under a collapsed folder and under an empty one.
    @Test(arguments: ["w1", "a1", "C", "E", "N", "N2", "n2"]) func everyPlaceTakesARowOrRefusesIt(_ id: String) {
        let shown = ShownOutline(Self.mixed)
        let height = shown.outline.frame.height
        let count = Self.count(shown.nodes)
        var moves = 0

        for x in [8.0, 26, 38, 120] {
            for y in stride(from: 1, through: height + 20, by: 11) {
                let drag = shown.drag(id)
                let answer = shown.hover(drag, x: x, y: y)
                let isTaken = shown.drop(drag)

                #expect(isTaken == (answer == .move))
                #expect(shown.rows == shown.wantedRows)
                #expect(Self.count(shown.nodes) == count)

                moves += isTaken ? 1 : 0
                shown.show(Self.mixed)
            }
        }

        #expect(moves > 40)
    }

    private static func count(_ nodes: [OutlineNode<Entry>]) -> Int {
        nodes.reduce(0) { $0 + 1 + count($1.children) }
    }

    @Test func nothingGoesIntoItself() {
        let shown = ShownOutline(Self.mixed)
        let drag = shown.drag("N")

        #expect(shown.hover(drag, x: 100, y: shown.middle("N2")) == [])
        #expect(!shown.drop(drag))
        #expect(shown.said.isEmpty)
    }

    @Test func aRefusedPlaceTakesNothing() {
        let shown = ShownOutline(Self.mixed)

        shown.rule = { _, _ in nil }

        let drag = shown.drag("w1")

        #expect(shown.hover(drag, x: 100, y: shown.below("a1")) == [])
        #expect(!shown.drop(drag))
    }

    @Test func theRulesAnswerIsWhereItLands() {
        let shown = ShownOutline(Self.mixed)

        shown.rule = { _, _ in .on("E") }

        let drag = shown.drag("w1")

        shown.hover(drag, x: 100, y: shown.below("a1"))
        #expect(shown.drop(drag))
        #expect(shown.rows.contains("2 w1"))
        #expect(shown.row("w1") == shown.row("E") + 1)
    }

    /// The rule is told the row under the pointer, over its whole height.
    @Test(arguments: ["mac", "a2", "C", "N", "bare"], [-0.45, 0, 0.45]) func theRuleKnowsTheRowUnderThePointer(_ id: String, part: Double) {
        let shown = ShownOutline(Self.mixed)
        var drops: [OutlineDrop<String>] = []

        shown.rule = { drop, _ in
            drops.append(drop)

            return drop.proposal
        }

        let drag = shown.drag("w1")

        shown.hover(drag, x: 100, y: shown.middle(id) + part * shown.outline.rect(ofRow: shown.row(id)).height)
        // Asked again after that, whether the drag may open the row by resting on it.
        #expect(drops.first?.over == id)
        #expect(drops.first?.isInUpperHalf == (part < 0))

        drops = []
        shown.hover(drag, x: 100, y: shown.below("bare") + 40)
        #expect(drops.first?.over == nil)
    }

    /// The place between two groups is proposed from the row above it too, whatever that is.
    @Test(arguments: [["w1", "w2"], ["w1", "C" - ["c1"]], ["w1", "A" + ["a1", "a2"]], ["w1", "E" + []]] as [[Outline]])
    func theEndOfAGroupIsReachedFromItsLastRow(_ rows: [Outline]) throws {
        let shown = ShownOutline([.group("mac", rows), .group("other", ["o"])])
        let last = shown.row("other") - 1
        let id = try #require(shown.coordinator.id(of: shown.outline.item(atRow: last)))
        var drops: [OutlineDrop<String>] = []

        shown.rule = { drop, _ in
            drops.append(drop)

            return drop.proposal
        }

        let drag = shown.drag("w1")

        for x in stride(from: 2.0, to: 200, by: 4) {
            shown.hover(drag, x: x, y: shown.below(id) - 2)
        }

        #expect(drops.allSatisfy { $0.over == id })
        #expect(drops.contains { $0.proposal == .between(parent: "mac", before: nil) || $0.proposal == .between(parent: nil, before: "other") })
    }

    /// The dragged item leaves its place: before it is before the next one that stays.
    @Test func theRuleMayAnswerWithThePlaceBeforeADraggedRow() {
        let shown = ShownOutline(["w1", "w2", "w3"])

        shown.rule = { _, _ in .between(parent: nil, before: "w2") }

        let drag = shown.drag("w2")

        shown.hover(drag, x: 100, y: shown.below("w3"))
        #expect(shown.coordinator.target == .between(parent: nil, before: "w3"))
        #expect(shown.drop(drag))
        #expect(shown.rows == ["0 w1", "0 w2", "0 w3"])
    }

    @Test func onlyWhatCanMoveIsDragged() {
        let shown = ShownOutline(Self.mixed)

        #expect(shown.coordinator.pasteboardItem(for: shown.coordinator.box("w1") as Any) != nil)
        #expect(shown.coordinator.pasteboardItem(for: shown.coordinator.box("mac") as Any) == nil)

        shown.coordinator.actions.move = nil
        #expect(shown.coordinator.pasteboardItem(for: shown.coordinator.box("w1") as Any) == nil)
    }

    @Test func aDragFromAnotherOutlineTakesNothing() {
        let shown = ShownOutline(["w1", "w2"])
        let other = ShownOutline(["w1", "w2"])
        let drag = other.drag("w1")

        #expect(shown.hover(drag, x: 100, y: shown.below("w2")) == [])
        #expect(!shown.drop(drag))
        #expect(shown.said.isEmpty)
    }

    // MARK: Changes during a drag

    @Test func rowsStayUntilTheDragEndsAndItLandsWhereItWasLetGo() {
        let shown = ShownOutline(["w1", "w2", "w3"])
        let drag = shown.drag("w1")

        shown.hover(drag, x: 100, y: shown.below("w2"))
        shown.show(["new", "w1", "w2", "w3"])
        #expect(shown.rows == ["0 w1", "0 w2", "0 w3"])

        #expect(shown.drop(drag))
        #expect(shown.rows == ["0 new", "0 w2", "0 w1", "0 w3"])
    }

    @Test func whatChangedMeanwhileShowsAfterADragThatMovesNothing() {
        let shown = ShownOutline(["w1", "w2"])

        _ = shown.drag("w1")
        shown.show(["w2", "new"])
        shown.coordinator.dragEnded()
        #expect(shown.rows == ["0 w2", "0 new"])
    }

    @Test func aDraggedRowThatIsGoneLandsNowhere() {
        let shown = ShownOutline(["w1", "w2", "w3"])
        let drag = shown.drag("w1")

        shown.hover(drag, x: 100, y: shown.below("w2"))
        shown.show(["w2", "w3"])
        #expect(!shown.drop(drag))
        #expect(shown.rows == ["0 w2", "0 w3"])
        #expect(shown.said.isEmpty)
    }

    @Test func aPlaceThatIsGoneTakesNothing() {
        let shown = ShownOutline(["w1", "A" + ["a1"], "w3"])
        let drag = shown.drag("w1")

        shown.hover(drag, x: 100, y: shown.middle("A"))
        shown.show(["w1", "w3"])
        #expect(!shown.drop(drag))
        #expect(shown.rows == ["0 w1", "0 w3"])
    }

    @Test func aFolderTheDragExpandsIsExpandedForTheRuleToo() {
        let shown = ShownOutline(["w1", "C" - ["c1"]])

        _ = shown.drag("w1")
        shown.outline.expandItem(shown.coordinator.box("C"))
        shown.show()

        #expect(shown.coordinator.tree.isExpanded("C"))
        #expect(shown.rows == ["0 w1", "0 C", "1 c1"])
        #expect(shown.said == ["expanded C"])
    }

    // MARK: The line

    @Test(arguments: ["A", "w2"]) func theLineIsAtThePointerAlsoBesideTheDraggedRow(_ above: String) throws {
        let shown = ShownOutline(["w1", "A" - ["a1"], "w2", "w3"])
        let drag = shown.drag("w2")

        shown.hover(drag, x: 26, y: shown.below(above))

        let line = try #require(shown.outline.subviews.first { !($0 is NSTableRowView) })

        #expect(abs(line.frame.midY - shown.below(above)) < 8)
        #expect(shown.coordinator.target == .between(parent: nil, before: "w3"))
    }

    @Test func theLineShowsTheLevelItLandsAt() throws {
        let shown = ShownOutline(Self.mixed)
        let drag = shown.drag("w1")

        func line() throws -> CGFloat {
            try #require(shown.outline.subviews.first { !($0 is NSTableRowView) }).frame.minX
        }

        shown.hover(drag, x: 100, y: shown.below("a2"))

        let inside = try line()

        shown.hover(drag, x: 15, y: shown.below("a2"))
        #expect(try line() == inside - shown.outline.indentationPerLevel)

        shown.hover(drag, x: 100, y: shown.below("a2"))
        #expect(try line() == inside)
    }
}
