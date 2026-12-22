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

    /// AppKit's own way opens the selected row's. One at a time, as each hears of every
    /// menu that opens.
    @Test(.serialized, arguments: ["mac", "A", "a1"]) func voiceOverOpensTheRowsMenuFromItsCell(_ id: String) async throws {
        let opened = Opened()

        let observer = NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: nil
        ) { notification in
            MainActor.assumeIsolated {
                let menu = notification.object as? NSMenu

                opened.titles.append(menu?.items.first?.title ?? "?")
                menu?.cancelTracking()
            }
        }

        defer {
            NotificationCenter.default.removeObserver(observer)
        }

        shown.window.orderFrontRegardless()
        #expect(shown.coordinator.cells[id]?.accessibilityPerformShowMenu() == true)
        try await wait { !opened.titles.isEmpty }
        #expect(opened.titles == ["Menu of \(id)"])
        shown.window.close()
    }

    private final class Opened {
        var titles: [String] = []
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
