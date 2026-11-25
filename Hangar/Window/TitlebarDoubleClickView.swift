//
//  TitlebarDoubleClickView.swift
//  Hangar
//

import AppKit

/// An invisible view that makes a double-click anywhere on the title bar of its window
/// do what System Settings asks for, as it does in other windows.
///
/// AppKit leaves the double-click to the view under the pointer. With a see-through title
/// bar, that is the SwiftUI content reaching up under it, which takes the click itself
/// most of the time, or the title, which ignores it. So the view watches the window's
/// clicks before any view gets them.
final class TitlebarDoubleClickView: NSView {
    private var monitor: Any?

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)

        guard newWindow == nil, let monitor else {
            return
        }

        NSEvent.removeMonitor(monitor)
        self.monitor = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard window != nil, monitor == nil else {
            return
        }

        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, self.isTitlebarDoubleClick(event) else {
                return event
            }

            self.perform(TitlebarDoubleClickAction(
                defaultsValue: UserDefaults.standard.string(forKey: TitlebarDoubleClickAction.defaultsKey)
            ))

            // Taken here, so AppKit, when it does see the click, does not act on it a second time.
            return nil
        }
    }

    /// A second click on the title bar of this window that lands on no control: not on
    /// the window's buttons, and not on a toolbar item.
    private func isTitlebarDoubleClick(_ event: NSEvent) -> Bool {
        guard let window, event.window === window, event.clickCount == 2 else {
            return false
        }

        guard event.locationInWindow.y >= window.contentLayoutRect.maxY else {
            return false
        }

        guard let frameView = window.contentView?.superview else {
            return false
        }

        let point = frameView.convert(event.locationInWindow, from: nil)
        var view = frameView.hitTest(point)

        while let current = view {
            if let control = current as? NSControl, !Self.isTitle(control) {
                return false
            }

            view = current.superview
        }

        return true
    }

    /// Whether the control is a text the person cannot edit or select, such as the window's title.
    private static func isTitle(_ control: NSControl) -> Bool {
        guard let field = control as? NSTextField else {
            return false
        }

        return !field.isEditable && !field.isSelectable
    }

    private func perform(_ action: TitlebarDoubleClickAction) {
        switch action {
        case .zoom:
            window?.zoom(nil)

        case .minimize:
            window?.miniaturize(nil)

        case .nothing:
            break
        }
    }
}
