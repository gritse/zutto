//
//  PopoverOutline.swift
//  SidebarOutlineTests
//

import AppKit
import SwiftUI
import Testing
@testable import SidebarOutline

/// The whole view, as SwiftUI shows it, in a window that no one looks at.
final class PopoverOutline {
    @Observable final class Model {
        var nodes: [OutlineNode<Entry>] = []
        var popover: String?
        var selection: String?

        /// The popovers whose content is shown.
        var contents: [String] = []
    }

    private struct Shown: View {
        @Bindable var model: Model

        var body: some View {
            SidebarOutline(model.nodes, selection: $model.selection) { EntryRow(entry: $0) }
                .rowPopover($model.popover) { id in
                    Text(id)
                        .padding()
                        .onAppear { model.contents.append(id) }
                        .onDisappear { model.contents.removeAll { $0 == id } }
                }
        }
    }

    let model = Model()
    let window: NSWindow

    var contents: [String] { model.contents }

    var outline: OutlineView? {
        Self.outline(in: window.contentView)
    }

    init(_ outline: [Outline]) {
        _ = NSApplication.shared

        model.nodes = outline.map(\.node)
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 400),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: Shown(model: model))
        // A popover needs a window that is on the screen.
        window.orderFrontRegardless()
    }

    isolated deinit {
        window.close()
    }

    func openPopover(of id: String) async throws {
        try await wait { self.outline?.numberOfRows ?? 0 > 0 }
        model.popover = id
        try await wait { self.contents == [id] }
    }

    /// Waits until something is so, for at most five seconds.
    func wait(until isSo: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let end = ContinuousClock.now + .seconds(5)

        while !isSo() {
            try #require(ContinuousClock.now < end, sourceLocation: sourceLocation)
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    private static func outline(in view: NSView?) -> OutlineView? {
        guard let view, !(view is OutlineView) else {
            return view as? OutlineView
        }

        return view.subviews.lazy.compactMap { outline(in: $0) }.first
    }
}
