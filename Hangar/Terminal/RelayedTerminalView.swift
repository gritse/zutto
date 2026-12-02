//
//  RelayedTerminalView.swift
//  Hangar
//

import AppKit
import SwiftTerm

/// The terminal view of a tab behind the relay. It runs no shell: it shows the bytes it
/// is fed, and hands on what is typed into it, what it answers to programs, and what it
/// learns from the output. Like the other view it takes keyboard focus as soon as it
/// lands in a window and restyles itself whenever its config changes.
///
/// The view is its own SwiftTerm delegate, as `LocalProcessTerminalView` is, and does
/// for the clipboard what that view does.
final class RelayedTerminalView: TerminalView, TerminalViewDelegate, TabTerminal {
    var keyPressed: () -> Void = {}
    var returnPressed: () -> Void = {}

    /// Receives what the view sends to the shell: what is typed and pasted, what the
    /// mouse does in a program that reads it, and the terminal's answers to questions
    /// that reached it.
    var onInput: (ArraySlice<UInt8>) -> Void = { _ in }

    /// Called when the terminal may have another size: other columns and rows, or cells
    /// of another size in pixels.
    var onResize: () -> Void = {}

    /// Called when the view was styled again, so its colors may be other ones.
    var onRestyle: () -> Void = {}

    /// Receives the title a program gave the terminal.
    var onTitle: (String) -> Void = { _ in }

    /// Receives what programs report with the status protocol, OSC 7501.
    var onProgramStatus: ([TerminalProgramStatus]) -> Void = { _ in }

    var config: Config? {
        didSet {
            guard let config, config != oldValue else {
                return
            }

            style(with: config)
            onRestyle()
        }
    }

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
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()

        guard let config else {
            return
        }

        applyColors(of: config)
        onRestyle()
    }

    // MARK: TerminalViewDelegate

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        onResize()
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        onTitle(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onInput(data)
    }

    func scrolled(source: TerminalView, position: Double) {}

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        onProgramStatus(records)
    }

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
