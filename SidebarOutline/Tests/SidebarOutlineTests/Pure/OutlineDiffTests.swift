//
//  OutlineDiffTests.swift
//  SidebarOutlineTests
//

import Testing
@testable import SidebarOutline

nonisolated struct OutlineDiffTests {
    private func steps(_ old: [Outline], _ new: [Outline]) -> [OutlineStep<String>] {
        OutlineDiff.steps(from: tree(old), to: tree(new))
    }

    @Test func nothingChangesNothing() {
        #expect(steps(["a", "F" + ["b"]], ["a", "F" + ["b"]]).isEmpty)
    }

    @Test func aNewItemIsInsertedInItsPlace() {
        #expect(steps(["a", "c"], ["a", "b", "c"]) == [.insert("b", at: 1, under: nil)])
    }

    @Test func aNewFolderComesBeforeWhatIsInIt() {
        #expect(steps([], ["F" + ["a"]]) == [.insert("F", at: 0, under: nil), .insert("a", at: 0, under: "F")])
    }

    @Test func anItemThatIsGoneIsRemovedWithWhatIsUnderIt() {
        #expect(steps(["a", "F" + ["b", "c"]], ["a"]) == [.remove("F")])
    }

    @Test func oneItemMovedDownIsOneMove() {
        #expect(steps(["a", "b", "c", "d"], ["b", "c", "a", "d"]) == [.move("a", to: 2, under: nil)])
    }

    @Test func oneItemMovedUpIsOneMove() {
        #expect(steps(["a", "b", "c", "d"], ["d", "a", "b", "c"]) == [.move("d", to: 0, under: nil)])
    }

    @Test func anItemMovesIntoAFolder() {
        #expect(steps(["a", "F" + ["b"]], ["F" + ["b", "a"]]) == [.move("a", to: 1, under: "F")])
    }

    @Test func anItemMovesOutOfAFolder() {
        #expect(steps(["F" + ["a", "b"], "c"], ["F" + ["a"], "b", "c"]) == [.move("b", to: 1, under: nil)])
    }

    @Test func whatIsInAFolderThatGoesStays() {
        #expect(steps(["a", "F" + ["b", "c"], "d"], ["a", "b", "c", "d"]) == [
            .move("b", to: 1, under: nil),
            .move("c", to: 2, under: nil),
            .remove("F"),
        ])
    }

    @Test func aParentAndItsChildChangePlaces() {
        #expect(steps(["F" + ["G" + ["a"]]], ["G" + ["F" + ["a"]]]) == [
            .move("G", to: 0, under: nil),
            .move("F", to: 0, under: "G"),
            .move("a", to: 0, under: "F"),
        ])
    }

    @Test func whatIsExpandedIsNoStep() {
        #expect(steps(["F" + ["a"]], ["F" - ["a"]]).isEmpty)
    }

    /// Taking the steps one by one on a tree of plain arrays ends at the new tree, and an
    /// item that stays is never removed.
    @Test func randomTreesBecomeEachOther() {
        var generator = Seeded(state: 27)

        for round in 0..<5000 {
            let old = OutlineTree([OutlineNode<Entry>].random(using: &generator))
            let new = OutlineTree([OutlineNode<Entry>].random(using: &generator))
            var listed = ListedTree(old)

            for step in OutlineDiff.steps(from: old, to: new) {
                if case .remove(let id) = step {
                    #expect(!new.contains(id), "round \(round)")
                }

                let trouble = listed.take(step)

                #expect(trouble == nil, "round \(round)")
            }

            #expect(listed == ListedTree(new), "round \(round)")
        }
    }
}
