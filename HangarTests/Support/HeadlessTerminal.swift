//
//  HeadlessTerminal.swift
//  HangarTests
//

import Foundation
import SwiftTerm
@testable import Hangar

/// A SwiftTerm terminal without a view, for tests that paint one terminal into another
/// and compare where the two end up.
nonisolated final class HeadlessTerminal {
    let host = RelayScreenHost()
    let terminal: Terminal

    /// Escape sequences are written with `\u{1B}` for `ESC`.
    static let probes: [String] = RelayModes.privateModes.map { "\u{1B}[?\($0)$p" }
        + RelayModes.ansiModes.map { "\u{1B}[\($0)$p" }
        + ["\u{1B}P$qr\u{1B}\\", "\u{1B}P$qs\u{1B}\\", "\u{1B}P$qm\u{1B}\\", "\u{1B}P$q q\u{1B}\\", "\u{1B}[?u", "\u{1B}[6n"]

    init(cols: Int = 80, rows: Int = 24) {
        terminal = Terminal(delegate: host, options: TerminalOptions(cols: cols, rows: rows))
    }

    /// Gives the terminal bytes to read.
    ///
    /// - Returns: What it sent back for them.
    @discardableResult
    func feed(_ bytes: [UInt8]) -> [UInt8] {
        terminal.feed(byteArray: bytes)

        return host.takeSent()
    }

    @discardableResult
    func feed(_ text: String) -> String {
        String(decoding: feed(Array(text.utf8)), as: UTF8.self)
    }

    /// The terminal's paint, built as the relay's screen builds it.
    func paint() -> RelayPaint {
        RelayPainter(terminal: terminal, host: host) { [self] bytes in
            feed(bytes)
        }
        .paint()
    }

    /// The paint as one text, for a test that looks for a sequence in it.
    func paintText() -> String {
        paint().steps.map { String(decoding: $0.bytes, as: UTF8.self) }.joined()
    }

    /// Does with a paint what a window's terminal view does: for each step it takes the
    /// step's size, which resets it as SwiftTerm's view resets its terminal on a resize
    /// (`AppleTerminalView.swift` 5410 at `6d86d9f`), and reads the step's bytes.
    func read(_ paint: RelayPaint) {
        for step in paint.steps {
            terminal.resize(cols: step.cols, rows: step.rows)
            terminal.softReset()
            feed(step.bytes)
        }
    }

    /// A terminal of the size of the paint's first step that has read the paint.
    static func painted(with paint: RelayPaint) -> HeadlessTerminal {
        let fresh = HeadlessTerminal(cols: paint.steps.first?.cols ?? 80, rows: paint.steps.first?.rows ?? 24)

        fresh.read(paint)

        return fresh
    }

    // MARK: What tells two terminals apart

    /// The scrollback and the screen, with every cell's text and look.
    var screen: String {
        terminal.contentSnapshot(region: .all, buffer: .normal).withoutColors.ansiRepresentation()
    }

    /// The screen a full-screen program draws on.
    var alternateScreen: String {
        terminal.contentSnapshot(region: .all, buffer: .alt).withoutColors.ansiRepresentation()
    }

    var cursor: String {
        let cursor = terminal.getCursorLocation()

        return "\(cursor.x),\(cursor.y)"
    }

    var inputState: String {
        String(describing: terminal.inputStateSnapshot())
    }

    var fingerprint: ScreenFingerprint {
        let normal = terminal.contentSnapshot(region: .all, buffer: .normal)
        let alternate = normal.inputState.isAlternateBuffer ? terminal.contentSnapshot(region: .all, buffer: .alt) : nil

        return ScreenFingerprint(normal: normal, alternate: alternate)
    }

    /// What the terminal answers to a list of questions about its modes, its margins,
    /// its pen, its cursor and the kitty keyboard flags.
    var answers: String {
        Self.probes.map { feed($0) }.joined(separator: " ").replacingOccurrences(of: "\u{1B}", with: "^[")
    }
}
