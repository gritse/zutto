//
//  WindowSizerView.swift
//  Hangar
//

import AppKit
import os

/// An invisible view that gives its window the size of a grid of terminal cells: the
/// cells and their padding, with the sidebar beside them, and the title bar and the tab
/// strip, when it shows, above them. The window is kept on the screen's visible frame,
/// its top-left corner where it was. A full screen window keeps its size.
///
/// A bar with a note about this Mac's agent is not counted: it goes once the agent
/// answers, and the terminal would be a bar too tall from then on.
///
/// It sizes the window on the run loop's next turn, once SwiftUI has laid it out and
/// put it where it remembered it, so that the sidebar has its width.
final class WindowSizerView: NSView {
    private static let logger = Logger(subsystem: "com.secfolder.Hangar", category: "Window")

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

        guard !window.styleMask.contains(.fullScreen) else {
            request.sized()

            return
        }

        let config = request.config
        let titleBar = window.contentRect(forFrameRect: window.frame).height - window.contentLayoutRect.height
        let content = request.grid.contentSize(
            cell: config.cellSize(backingScale: window.backingScaleFactor),
            padding: CGSize(width: config.paddingX, height: config.paddingY),
            chrome: CGSize(
                width: request.isSidebarHidden ? 0 : sidebarWidth(in: window),
                height: titleBar + (request.showsTabStrip ? TabStrip.height : 0)
            )
        )
        let contentRect = CGRect(origin: .zero, size: WindowSizing.atLeastMinimum(content, titleBar: titleBar))

        window.setFrame(WindowSizing.frame(size: window.frameRect(forContentRect: contentRect).size, keepingTopLeftOf: window.frame, in: screen.visibleFrame), display: true)
        request.sized()
    }

    /// The width of the window's sidebar, which is shown. 0, said in the log, when it
    /// cannot be found.
    private func sidebarWidth(in window: NSWindow) -> CGFloat {
        guard let contentView = window.contentView,
              let controller = Self.splitView(in: contentView)?.delegate as? NSSplitViewController,
              let sidebar = controller.splitViewItems.first(where: { $0.behavior == .sidebar }),
              !sidebar.isCollapsed
        else {
            Self.logger.error("The sidebar's width could not be found: the window is sized as if it were hidden")

            return 0
        }

        return sidebar.viewController.view.frame.width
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
