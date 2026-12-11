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
/// The view is its own SwiftTerm delegate, as `LocalProcessTerminalView` is, and does
/// for the clipboard what that view does.
final class RelayedTerminalView: TerminalView, TerminalViewDelegate, TabTerminal {
    var keyPressed: () -> Void = {}
    var returnPressed: () -> Void = {}
    var imagesPasted: ((ImagePasteTrigger, ImagePasteKey) -> Void)?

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
    /// program is told that the terminal turned light or dark only after it, so that
    /// whatever it asks next is answered with the new colors.
    var onRestyle: () -> Void = {}

    var config: Config? {
        didSet {
            guard let config, config != oldValue else {
                return
            }

            let scheme = colorScheme

            style(with: config)
            styledAppearance = effectiveAppearance.name
            onRestyle()
            announceColorScheme(changedFrom: scheme)
        }
    }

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
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        guard let window else {
            return
        }

        window.makeFirstResponder(self)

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

        guard let config, effectiveAppearance.name != styledAppearance else {
            return
        }

        let scheme = colorScheme

        applyColors(of: config)
        styledAppearance = effectiveAppearance.name
        onRestyle()
        announceColorScheme(changedFrom: scheme)
    }

    /// A file copied in Finder is pasted as its path, not as the name it brings as text.
    /// In a tab on another machine an image is sent there in place of a paste.
    override func paste(_ sender: Any) {
        guard !sendPastedImages(from: .general, for: .commandV), !pasteFiles(from: .general) else {
            return
        }

        super.paste(sender)
    }

    // MARK: TerminalViewDelegate

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        onResize()
    }

    func setTerminalTitle(source: TerminalView, title: String) {}

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onInput(data)
    }

    func scrolled(source: TerminalView, position: Double) {}

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {}

    func clipboardCopy(source: TerminalView, content: Data) {
        guard let text = String(data: content, encoding: .utf8) else {
            return
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func clipboardRead(source: TerminalView) -> Data? {
        NSPasteboard.general.string(forType: .string)?.data(using: .utf8)
    }
}
