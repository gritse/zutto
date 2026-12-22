//
//  FidelityTests.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// The outline against a sidebar's `List` with the same rows, in a window each: it tells
/// when a new macOS changes the `List`, whose numbers are in this folder's `README.md`.
/// It knows only the icon size the Mac is set to. What it cannot see, the colours and
/// where the text is, the demo app's pictures show.
struct FidelityTests {
    private static let tree: [Outline] = [
        .group("This Mac", ["w1", "A" + ["a1", "a2"], "w2", "C" - ["c1"], "E" + [], "N" + ["N1" + ["n1"], "n2"]]),
        .group("Attic", ["x1", "X" + ["x2"]]),
        .group("Bare", []),
    ]

    @Test func everyRowIsWhereTheListHasIt() async throws {
        let nodes = nodes(Self.tree)
        let today = window(of: TodayList(nodes: nodes))
        let ours = window(of: SidebarOutline(nodes, selection: .constant("a1"), label: "Rows") { ListedRow(entry: $0) })

        try await wait { rows(in: today).count == 17 && rows(in: ours).count == 17 }

        // The `List` measures its rows after it first shows them.
        try? await wait { rows(in: today) == rows(in: ours) }
        #expect(rows(in: today) == rows(in: ours))
        #expect(levels(in: today) == levels(in: ours))
        #expect(arrows(in: today).count == 6)
        #expect(arrows(in: today) == arrows(in: ours))
    }

    private func window(of view: some View) -> NSWindow {
        _ = NSApplication.shared

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 700),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.layoutIfNeeded()

        return window
    }

    private func rows(in window: NSWindow) -> [NSRect] {
        guard let outline = outline(in: window.contentView) else {
            return []
        }

        window.layoutIfNeeded()

        return (0..<outline.numberOfRows).map { outline.rect(ofRow: $0) }
    }

    private func levels(in window: NSWindow) -> [Int] {
        guard let outline = outline(in: window.contentView) else {
            return []
        }

        return (0..<outline.numberOfRows).map { outline.level(forRow: $0) }
    }

    /// How far down the pictures of the folders' arrows are.
    private func arrows(in window: NSWindow) -> [CGFloat] {
        guard let outline = outline(in: window.contentView) else {
            return []
        }

        return (0..<outline.numberOfRows).compactMap { row in
            let button = outline.rowView(atRow: row, makeIfNecessary: true)?.subviews.first {
                $0.identifier == NSOutlineView.disclosureButtonIdentifier
            }

            return button?.subviews.first.map { $0.convert($0.bounds, to: outline).minY }
        }
    }

    private func outline(in view: NSView?) -> NSOutlineView? {
        guard let view, !(view is NSOutlineView) else {
            return view as? NSOutlineView
        }

        return view.subviews.lazy.compactMap { outline(in: $0) }.first
    }
}
