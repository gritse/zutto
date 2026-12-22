//
//  ScrolledDragTests.swift
//  SidebarOutlineTests
//

import AppKit
import Testing
@testable import SidebarOutline

/// The rows scroll under a drag that rests at an edge, and AppKit says nothing of it as the
/// pointer has not moved. What is lit, or where the line is, is where a drop lands.
struct ScrolledDragTests {
    /// Folders with some rows in each, none of them next to where the drag began.
    private static let rows = (0..<20).map { folder in
        Outline(stringLiteral: "F\(folder)") + ["a", "b"].map { Outline(stringLiteral: "f\(folder)\($0)") }
    }

    private let shown = ShownOutline([.group("mac", ["w"] + Self.rows)], height: 300)

    /// The items whose rows are lit.
    private var lit: [String] {
        (0..<shown.outline.numberOfRows)
            .filter { shown.outline.rowView(atRow: $0, makeIfNecessary: false)?.isTargetForDropOperation == true }
            .compactMap { shown.coordinator.id(of: shown.outline.item(atRow: $0)) }
    }

    /// The edge between rows the line is at.
    private var line: CGFloat? {
        shown.outline.subviews.first { !($0 is NSTableRowView) }?.frame.midY
    }

    private func scroll(to y: CGFloat) {
        shown.outline.scroll(NSPoint(x: 0, y: y))
        shown.window.layoutIfNeeded()
    }

    @Test(arguments: [1.0, 8, 32, 50, 96, 250]) func theLitFolderFollowsThePointer(step: CGFloat) throws {
        shown.rule = { drop, tree in
            switch drop.proposal {
            case .on(let id): .on(tree.parent(of: id) == "mac" ? id : tree.parent(of: id) ?? id)
            case .between(let parent, _): .on(parent ?? "mac")
            }
        }

        let drag = shown.drag("w")

        shown.hover(drag, x: 100, y: 200)

        for count in 1...12 {
            scroll(to: CGFloat(count) * step)

            let target = try #require(shown.coordinator.target)

            #expect(lit.map { OutlinePlace.on($0) } == [target])
        }

        let folder = try #require(lit.first)

        #expect(shown.drop(drag))
        #expect(shown.coordinator.tree.parent(of: "w") == folder)
    }

    @Test(arguments: [1.0, 8, 32, 50, 96, 250]) func theLineFollowsThePointer(step: CGFloat) throws {
        let drag = shown.drag("w")

        shown.hover(drag, x: 100, y: shown.below("f1a"))

        for count in 1...12 {
            scroll(to: CGFloat(count) * step)

            switch try #require(shown.coordinator.target) {
            case .on(let id):
                #expect(lit == [id])
                #expect(line == nil)

            case .between(_, let before):
                let line = try #require(line)

                #expect(lit == [])

                if let before {
                    #expect(abs(line - shown.outline.rect(ofRow: shown.row(before)).minY) < 8)
                }

                #expect(abs(line - shown.outline.convert(drag.draggingLocation, from: nil).y) < 24)
            }
        }

        let target = shown.coordinator.target

        #expect(shown.drop(drag))
        #expect(shown.said == ["moved"])
        #expect(shown.landed == target)
    }

    @Test func aDragThatHasLeftFindsNoPlace() {
        let drag = shown.drag("w")

        shown.hover(drag, x: 100, y: shown.below("f1a"))
        shown.outline.draggingExited(drag)
        scroll(to: 96)

        #expect(lit == [])
        #expect(line == nil)
    }
}
