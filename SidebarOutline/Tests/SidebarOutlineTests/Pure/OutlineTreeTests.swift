//
//  OutlineTreeTests.swift
//  SidebarOutlineTests
//

import Testing
@testable import SidebarOutline

nonisolated struct OutlineTreeTests {
    private let sample = tree(["a", "F" + ["b", "G" - ["c", "d"]], "e"])

    @Test func parentsAndChildren() {
        #expect(sample.children(of: nil) == ["a", "F", "e"])
        #expect(sample.children(of: "F") == ["b", "G"])
        #expect(sample.children(of: "a") == [])
        #expect(sample.parent(of: "c") == "G")
        #expect(sample.parent(of: "a") == nil)
        #expect(sample.contains("d"))
        #expect(!sample.contains("z"))
    }

    @Test func expandedIsAsTheNodesSay() {
        #expect(sample.isExpanded("F"))
        #expect(!sample.isExpanded("G"))
    }

    @Test func insideIsAtAnyDepth() {
        #expect(sample.isInside("c", "G"))
        #expect(sample.isInside("c", "F"))
        #expect(!sample.isInside("F", "F"))
        #expect(!sample.isInside("F", "c"))
    }

    @Test func theNextSiblingSkipsTheOnesItIsTold() {
        #expect(sample.sibling(after: "a") == "F")
        #expect(sample.sibling(after: "a", skipping: ["F"]) == "e")
        #expect(sample.sibling(after: "e") == nil)
    }

    @Test func anIdThatComesTwiceCountsOnce() {
        let twice = tree(["a", "F" + ["a", "b"]])

        #expect(twice.children(of: "F") == ["b"])
        #expect(twice.parent(of: "a") == nil)
    }

    @Test func aPlaceNamesTheItemItIsBefore() {
        #expect(sample.place(at: 1, under: "F", dragging: ["a"]) == .between(parent: "F", before: "G"))
        #expect(sample.place(at: 2, under: "F", dragging: ["a"]) == .between(parent: "F", before: nil))
        #expect(sample.place(at: 0, under: nil, dragging: ["c"]) == .between(parent: nil, before: "a"))
    }

    @Test func aPlaceIsNeverBeforeADraggedItem() {
        #expect(sample.place(at: 1, under: nil, dragging: ["F"]) == .between(parent: nil, before: "e"))
        #expect(sample.place(at: 1, under: nil, dragging: ["F", "e"]) == .between(parent: nil, before: nil))
    }

    @Test func anIndexIsAmongTheItemsAsTheyAre() {
        #expect(sample.index(before: "e", under: nil) == 2)
        #expect(sample.index(before: nil, under: "F") == 2)
        #expect(sample.index(before: "z", under: nil) == nil)
        #expect(sample.index(before: "e", under: "F") == nil)
        #expect(sample.index(before: nil, under: "z") == nil)
    }

    @Test func noPlaceIsInsideADraggedItem() {
        #expect(sample.isPlace(.on("F"), inside: ["F"]))
        #expect(sample.isPlace(.between(parent: "F", before: "b"), inside: ["F"]))
        #expect(sample.isPlace(.between(parent: "G", before: nil), inside: ["F"]))
        #expect(!sample.isPlace(.between(parent: nil, before: "F"), inside: ["F"]))
        #expect(!sample.isPlace(.on("a"), inside: ["F"]))
    }

    @Test func aDragOfAFolderAndWhatIsInItMovesTheFolder() {
        #expect(sample.topmost(of: ["c", "e", "F"]) == ["F", "e"])
    }
}
