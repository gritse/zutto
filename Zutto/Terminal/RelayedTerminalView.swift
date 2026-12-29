//
//  RelayedTerminalView.swift
//  Zutto
//

import AppKit
import SwiftTerm
import ZuttoRelay

/// The terminal view of a tab behind the relay. It runs no shell: it shows the bytes it
/// is fed, and hands on what is typed into it and what it answers to programs. Like the
/// other view it takes keyboard focus as soon as it lands in a window and restyles
/// itself whenever its config changes.
///
/// What a terminal learns from the output, a title or the status of a program, it does
/// not hand on: the session side reads the same output first and tells it
/// (`RelayOutput`), also while a tab has no view.
///
/// The view is its own SwiftTerm delegate (`RelayedTerminalView+Delegate.swift`).
final class RelayedTerminalView: TerminalView, TerminalViewDelegate, TabTerminal, SessionTerminal {
    var keyPressed: () -> Void = {}
    var returnPressed: () -> Void = {}
    var keyboardTaken: () -> Void = {}
    var takesKeyboardOnArrival: () -> Bool = { true }

    /// SwiftTerm says here when the view takes the keyboard or gives it up: the
    /// window is told when it takes it.
    override var hasFocus: Bool {
        get {
            super.hasFocus
        }
        set {
            super.hasFocus = newValue

            if newValue {
                keyboardTaken()
            }
        }
    }
    var imagesPasted: ((ImagePasteTrigger, ImagePasteOrigin) -> Void)?
    var clipboardAsked: ((ClipboardAsk) -> Void)?
    let clickedPicture = ClickedPicture()

    private var pointerAfterDrag = PointerAfterDrag()

    /// Whether a key typed here is refused, with a beep (`TerminalKeyMonitor`).
    var refusesTyping = false

    /// Receives what the view sends to the shell: what is typed and pasted, what the
    /// mouse does in a program that reads it, and the terminal's answers to questions
    /// that reached it.
    var onInput: (ArraySlice<UInt8>) -> Void = { _ in }

    /// Called when the terminal may have another size: other columns and rows, or cells
    /// of another size in pixels.
    var onResize: () -> Void = {}

    /// Called when the view was styled again, so its colors may be other ones. A
    /// program is told of other colors only after it, so that whatever it asks next
    /// is answered with them.
    var onRestyle: () -> Void = {}

    var config: Config? {
        didSet {
            guard let config, config != oldValue else {
                return
            }

            let before = windowColors

            windowColors = style(with: config)
            styledAppearance = stylingAppearance(for: config).name
            onRestyle()
            announceColors(windowColors, changedFrom: before)
        }
    }

    /// The colors the view was last styled with, as its terminal answers them, which
    /// the session is told. `nil` before the view has a config.
    private(set) var windowColors: WindowColors?

    /// The appearance the view's colors were last set under.
    private var styledAppearance: NSAppearance.Name?

    override init(frame: CGRect) {
        super.init(frame: frame)

        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)

        setUp()
    }

    private func setUp() {
        terminalDelegate = self

        // A path a program prints is opened from where the shell is, as in the other view.
        resolvesLinksAgainstShellDirectory = true

        registerForDrops()
    }

    /// The context menu is opened with the picture under the pointer.
    override func rightMouseDown(with event: NSEvent) {
        guard mayOpenContextMenu(with: event) else {
            super.rightMouseDown(with: event)
            return
        }

        openContextMenu(with: event) {
            super.rightMouseDown(with: event)
        }
    }

    override func contextMenuKeyDown(_ event: NSEvent) {
        guard !takesContextMenuKey(event) else {
            return
        }

        super.contextMenuKeyDown(event)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard let window else {
            return
        }

        if takesKeyboardOnArrival() {
            window.makeFirstResponder(self)
        }

        if let config {
            applyRenderer(of: config)
        }

        // The window may be on a display with another scale than the one the cells
        // were measured for.
        onResize()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()

        // Without a window the view measures nothing anew.
        if window != nil {
            onResize()
        }
    }

    /// The system colors a config falls back to follow the appearance, but SwiftTerm keeps
    /// a fixed value of each, taken when it is set. Without a theme for each appearance the
    /// config is the same in both, so nothing else sets them again after a switch.
    ///
    /// AppKit says that the appearance changed also when a view lands in a window that
    /// has the appearance the view had before. Then the colors are left alone: setting
    /// them takes back what a program set, which a view that was just painted from the
    /// tab's headless terminal carries.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()

        followAppearance()
    }

    /// Takes the colors of the appearance the view has now, when it was styled under
    /// another: also a view off screen, in no window, which AppKit does not tell of a
    /// switch, when the window applies its settings again (`TerminalSession.apply`).
    func followAppearance() {
        guard let config, stylingAppearance(for: config).name != styledAppearance else {
            return
        }

        let before = windowColors

        windowColors = applyColors(of: config)
        styledAppearance = stylingAppearance(for: config).name
        onRestyle()
        announceColors(windowColors, changedFrom: before)
    }

    /// A file copied in Finder is pasted as its path, not as the name it brings as text.
    /// In a tab on another machine an image is sent there in place of a paste.
    override func paste(_ sender: Any) {
        guard !takePaste(from: .general) else {
            return
        }

        super.paste(sender)
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        dropOperation(for: sender)
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        dropOperationWhileOver(sender)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        takeDrop(sender)
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        pointerAfterDrag.dragEnded()
    }

    override func pointerCursor(modifiers: NSEvent.ModifierFlags) -> NSCursor {
        pointerAfterDrag.pointerAsked(by: self)

        return super.pointerCursor(modifiers: modifiers)
    }
}
