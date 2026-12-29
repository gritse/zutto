//
//  ZuttoTerminalView.swift
//  Zutto
//

import AppKit
import SwiftTerm
import ZuttoRelay

/// The terminal view of a tab whose shell it runs itself: it takes keyboard focus as
/// soon as it lands in a window and restyles itself whenever its config changes.
///
/// A tab behind the relay has a `RelayedTerminalView` instead.
final class ZuttoTerminalView: LocalProcessTerminalView, TabTerminal {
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

    /// A tab whose view runs its shell has nothing to wait for.
    var refusesTyping: Bool {
        false
    }

    /// The colors the view was last styled with, as its terminal answers them.
    private(set) var styledColors: WindowColors?

    var config: Config? {
        didSet {
            guard let config, config != oldValue else {
                return
            }

            let before = styledColors

            styledColors = style(with: config)
            announceColors(styledColors, changedFrom: before)
        }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)

        registerForDrops()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)

        registerForDrops()
    }

    /// What a program asks of the clipboard goes to the window, which decides.
    override func clipboardCopy(source: TerminalView, content: Data) {
        reportClipboardWrite(content)
    }

    override func clipboardRead(source: TerminalView, selection: String) -> Data? {
        clipboardAsked?(.read(selection: selection))

        return nil
    }

    /// Never asked: SwiftTerm asks the read with its selection, above.
    override func clipboardRead(source: TerminalView) -> Data? {
        nil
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

        if takesKeyboardOnArrival() {
            window?.makeFirstResponder(self)
        }

        if let config {
            applyRenderer(of: config)
        }
    }

    /// The system colors a config falls back to follow the appearance, but SwiftTerm keeps
    /// a fixed value of each, taken when it is set. Without a theme for each appearance the
    /// config is the same in both, so nothing else sets them again after a switch.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()

        guard let config else {
            return
        }

        let before = styledColors

        styledColors = applyColors(of: config)
        announceColors(styledColors, changedFrom: before)
    }

    /// A file copied in Finder is pasted as its path, not as the name it brings as text.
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
