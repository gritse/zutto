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
        var popover: Popover?
        var selection: String?
    }

    /// The popover of an item's row, or of the icon in it.
    struct Popover: Identifiable {
        let id: String
        let item: String
        let isAtIcon: Bool

        init(id: String, item: String? = nil, isAtIcon: Bool = false) {
            self.id = id
            self.item = item ?? id
            self.isAtIcon = isAtIcon
        }
    }

    private struct Shown: View {
        @Bindable var model: Model

        var body: some View {
            SidebarOutline(model.nodes, selection: $model.selection, label: "Rows") { ListedRow(entry: $0) }
                .rowPopover($model.popover, beside: { $0.isAtIcon ? .icon($0.item) : .row($0.item) }) { popover in
                    Text(popover.id)
                        .padding()
                }
        }
    }

    let model = Model()
    let window: NSWindow

    /// Whether a popover is up beside a row, which is a window of its own.
    var hasPopover: Bool {
        window.childWindows?.isEmpty == false
    }

    /// Where that window is.
    var popoverFrame: NSRect? {
        window.childWindows?.first?.frame
    }

    var outline: OutlineView? {
        Self.outline(in: window.contentView)
    }

    init(_ outline: [Outline]) {
        _ = NSApplication.shared

        model.nodes = outline.map(\.node)
        window = Self.window(of: Shown(model: model))
    }

    isolated deinit {
        window.close()
    }

    func openPopover(of id: String, atIcon isAtIcon: Bool = false) async throws {
        try await wait { self.outline?.numberOfRows ?? 0 > 0 }
        model.popover = Popover(id: id, isAtIcon: isAtIcon)
        try await wait { self.hasPopover }
    }

    /// A window with a view, on the screen, as a popover needs it there.
    static func window(of view: some View) -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 400),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()

        return window
    }

    private static func outline(in view: NSView?) -> OutlineView? {
        guard let view, !(view is OutlineView) else {
            return view as? OutlineView
        }

        return view.subviews.lazy.compactMap { outline(in: $0) }.first
    }
}
