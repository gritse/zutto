//
//  WindowSizerView.swift
//  Hangar
//

import AppKit

/// An invisible view that gives its window the size of a grid of terminal cells: the
/// cells and their padding, with the sidebar beside them and the title bar above them,
/// kept on the screen's visible frame, its top-left corner where it was. The tab strip
/// is not counted: with one tab it does not show, unless the config says always.
///
/// It sizes the window on the run loop's next turn, once SwiftUI has laid it out and
/// put it where it remembered it, so that the sidebar has its width.
final class WindowSizerView: NSView {
    struct Request {
        let grid: WindowGrid
        let config: Config
        let sized: () -> Void
    }

    private var pending: Request?

    func request(_ request: Request?) {
        pending = request
        sizeLater()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        sizeLater()
    }

    private func sizeLater() {
        guard pending != nil, window != nil else {
            return
        }

        RunLoop.main.perform { [weak self] in
            self?.size()
        }
    }

    private func size() {
        guard let request = pending, let window, let screen = window.screen ?? NSScreen.main else {
            return
        }

        pending = nil

        let config = request.config
        let content = request.grid.contentSize(
            cell: config.cellSize(backingScale: window.backingScaleFactor),
            padding: CGSize(width: config.paddingX, height: config.paddingY),
            chrome: CGSize(
                width: sidebarWidth(in: window) + Self.scrollerWidth,
                height: window.frame.height - window.contentLayoutRect.height
            )
        )
        let frameSize = window.frameRect(forContentRect: CGRect(origin: .zero, size: WindowSizing.atLeastMinimum(content))).size

        window.setFrame(WindowSizing.frame(size: frameSize, keepingTopLeftOf: window.frame, in: screen.visibleFrame), display: true)
        request.sized()
    }

    /// The width of the window's sidebar, or 0 while it is hidden.
    private func sidebarWidth(in window: NSWindow) -> CGFloat {
        guard let contentView = window.contentView,
              let controller = Self.splitView(in: contentView)?.delegate as? NSSplitViewController,
              let sidebar = controller.splitViewItems.first(where: { $0.behavior == .sidebar }),
              !sidebar.isCollapsed
        else {
            return 0
        }

        return sidebar.viewController.view.frame.width
    }

    /// The width SwiftTerm keeps beside the text for its scroller, which it does only
    /// while scroll bars always show.
    private static var scrollerWidth: CGFloat {
        NSScroller.preferredScrollerStyle == .legacy ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
    }

    /// The first split view under the view, which is the window's `NavigationSplitView`.
    private static func splitView(in view: NSView) -> NSSplitView? {
        if let splitView = view as? NSSplitView {
            return splitView
        }

        for subview in view.subviews {
            if let found = splitView(in: subview) {
                return found
            }
        }

        return nil
    }
}
