//
//  MenuTests.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// Whose menu opens, by a right click and for VoiceOver.
struct MenuTests {
    private let shown = ShownOutline([.group("mac", ["w1", "A" + ["a1"]])], selection: "a1")

    init() {
        shown.coordinator.actions.menu = OutlineMenu(
            isOffered: { $0 != "w1" },
            content: { id in AnyView(Button("Menu of \(id ?? "nothing")") {}) }
        )
        shown.show()
    }

    /// Any row's, not the selected one's, and the selection stays.
    @Test(arguments: ["mac", "A", "a1"]) func aRightClickOpensTheRowsMenu(_ id: String) throws {
        let menu = try #require(shown.outline.menu(for: rightClick(at: shown.middle(id))))

        #expect(titles(of: menu) == ["Menu of \(id)"])
        #expect(shown.outline.menu === menu)
        #expect(shown.selectedRow == "a1")
        #expect(shown.said.isEmpty)
    }

    @Test func theEmptySpaceHasItsOwn() throws {
        let menu = try #require(shown.outline.menu(for: rightClick(at: shown.below("a1") + 50)))

        #expect(titles(of: menu) == ["Menu of nothing"])
    }

    @Test func aRowWithoutAMenuOpensNone() throws {
        #expect(try shown.outline.menu(for: rightClick(at: shown.middle("w1"))) == nil)
    }

    /// AppKit's own way asks for the selected row's. No menu opens here: it would hold up
    /// every other test until it closes.
    @Test(arguments: ["mac", "A", "a1"]) func voiceOverAsksForTheRowsMenuFromItsCell(_ id: String) async throws {
        var asked: [Int] = []

        shown.outline.menuOfRow = { row in
            asked.append(row)

            return nil
        }

        #expect(shown.coordinator.cells[id]?.accessibilityPerformShowMenu() == true)
        try await wait { !asked.isEmpty }
        #expect(asked == [shown.row(id)])
    }

    @Test func voiceOverIsToldThatARowHasNoMenu() {
        #expect(shown.coordinator.cells["w1"]?.accessibilityPerformShowMenu() == false)
    }

    /// A row that comes in between moves the others down.
    @Test func voiceOverGetsTheRowsMenuAlsoWhenRowsChangeBeforeItOpens() async throws {
        var asked: [Int] = []

        shown.outline.menuOfRow = { row in
            asked.append(row)

            return nil
        }

        #expect(shown.coordinator.cells["A"]?.accessibilityPerformShowMenu() == true)
        shown.show([.group("mac", ["new", "w1", "A" + ["a1"]])])
        try await wait { !asked.isEmpty }
        #expect(asked == [shown.row("A")])
        #expect(asked == [3])
    }

    private func titles(of menu: NSMenu) -> [String] {
        menu.update()

        return menu.items.map(\.title)
    }

    private func rightClick(at y: CGFloat) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: .rightMouseDown,
            location: shown.outline.convert(NSPoint(x: 100, y: y), to: nil),
            modifierFlags: [],
            timestamp: 0,
            windowNumber: shown.window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ))
    }
}
