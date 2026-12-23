//
//  ViewlessTerminal.swift
//  ZuttoTests
//

import Foundation
import SwiftTerm
@testable import ZuttoProtocol
@testable import ZuttoRelay

extension RelayPaint {
    /// The size a terminal has once it has read the paint: the headless terminal's.
    var size: (cols: Int, rows: Int) {
        (steps.last?.cols ?? 0, steps.last?.rows ?? 0)
    }
}

/// A SwiftTerm terminal without a view, for tests that paint one terminal into another
/// and compare where the two end up.
nonisolated final class ViewlessTerminal {
    let host: RelayScreenHost
    let terminal: Terminal

    /// Escape sequences are written with `\u{1B}` for `ESC`.
    static let probes: [String] = RelayModes.privateModes.map { "\u{1B}[?\($0)$p" }
        + RelayModes.ansiModes.map { "\u{1B}[\($0)$p" }
        + ["\u{1B}P$qr\u{1B}\\", "\u{1B}P$qs\u{1B}\\", "\u{1B}P$qm\u{1B}\\", "\u{1B}P$q q\u{1B}\\", "\u{1B}P$q\"q\u{1B}\\", "\u{1B}[?u", "\u{1B}[6n"]

    init(cols: Int = 80, rows: Int = 24) {
        let host = RelayScreenHost()

        self.host = host
        terminal = Terminal(delegate: host, options: TerminalOptions(cols: cols, rows: rows))
    }

    /// The headless terminal of a relay's screen, to compare it with another terminal.
    init(of screen: RelayScreen) {
        host = screen.host
        terminal = screen.terminal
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
    /// (`AppleTerminalView.swift` 5450–5459 at `31daa86`), and reads the step's bytes.
    func read(_ paint: RelayPaint) {
        for step in paint.steps {
            terminal.resize(cols: step.cols, rows: step.rows)
            terminal.softReset()
            feed(step.bytes)
        }
    }

    /// A terminal of the size of the paint's first step that has read the paint.
    /// - Parameter colors: The colors the window styled its terminal with, as it styles
    ///   the session's: the palette entries no program set follow from them, and the
    ///   paint leaves them out.
    static func painted(with paint: RelayPaint, styledWith colors: WindowColors? = nil) -> ViewlessTerminal {
        let fresh = ViewlessTerminal(cols: paint.steps.first?.cols ?? 80, rows: paint.steps.first?.rows ?? 24)

        if let colors {
            fresh.terminal.installPalette(colors: colors.palette.map(\.terminalColor))
        }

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

    /// What SwiftTerm keeps besides the cells, the colors and the modes: the character
    /// sets, whether the cursor waits to wrap, and each screen's margins, tab stops,
    /// saved cursor and kitty keyboard flags.
    var restorableState: String {
        String(describing: terminal.restorableState())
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

    /// What this terminal differs from another one in, each with the place where the
    /// two first differ. Nothing when they are where each other is.
    ///
    /// - Parameter asking: Whether both are also asked the questions of `probes`, which
    ///   only terminals that are between sequences answer.
    func differences(from other: ViewlessTerminal, asking: Bool = true) -> [String] {
        var compared: [(String, String, String)] = [
            ("screen", screen, other.screen),
            ("alternate screen", alternateScreen, other.alternateScreen),
            ("cursor", cursor, other.cursor),
            ("input state", inputState, other.inputState),
            ("restorable state", restorableState, other.restorableState),
            ("title", host.title ?? "-", other.host.title ?? "-"),
            ("status", String(describing: host.programStatus), String(describing: other.host.programStatus)),
            ("directory", terminal.hostCurrentDirectory ?? "-", other.terminal.hostCurrentDirectory ?? "-"),
            ("colors", "\(fingerprint.colors)", "\(other.fingerprint.colors)"),
        ]

        if asking {
            compared.append(("answers", answers, other.answers))
        }

        return compared.compactMap { name, mine, theirs in
            guard mine != theirs else {
                return nil
            }

            let shared = mine.commonPrefix(with: theirs).count
            let start = max(shared - 30, 0)

            func excerpt(_ text: String) -> String {
                String(reflecting: String(text.dropFirst(start).prefix(90)))
            }

            return "\(name) at \(shared): \(excerpt(mine)) and not \(excerpt(theirs))"
        }
    }
}
