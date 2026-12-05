//
//  RelayPainter.swift
//  Hangar
//

import SwiftTerm

/// Builds the paint of a headless terminal: the bytes that bring a fresh terminal of the
/// same emulator to where this one is. herdr-core's holder does the same for a viewer
/// that attaches (`viewers.rs` at `d214843`), and so will a session that outlives the
/// app, for an app that starts anew.
///
/// The paint, in the order a terminal reads it:
///
/// 1. `SUB` and `ESC \`, which leave a parser between sequences and holding no half
///    character, wherever it was. The headless terminal is given the same first, so both
///    are at the same place in the output.
/// 2. The scrollback and the screen.
/// 3. With a full-screen program: the cursor behind it, the switch to its screen, and
///    that screen.
/// 4. The colors: the two default colors, the palette, and the cursor's color when a
///    program set one.
/// 5. The saved cursor, the margins, the cursor and the pen (`RelayPainter+State.swift`).
/// 6. The modes that differ from a new terminal's (`RelayModes`).
/// 7. The title, the shell's directory and what programs report
///    (`RelayPainter+Status.swift`).
///
/// The rows come first because `ansiRepresentation()` writes them for a terminal that
/// wraps, has no margins, and neither inserts nor counts from a margin.
///
/// What SwiftTerm does not let be read is not in the paint, and is lost: see
/// `docs/server-research.md`, section 12.3.
nonisolated struct RelayPainter {
    /// What brings any parser to ground and drops half a character it holds. `SUB`
    /// cancels every sequence, which `CAN` does not, and `ESC` drops the bytes of a
    /// character that is still arriving (`EscapeSequenceParser.swift` at `6d86d9f`).
    /// `ESC \` does nothing outside a string.
    static let ground: [UInt8] = [0x1A, 0x1B, 0x5C]

    let terminal: Terminal

    /// What the terminal answers into, which keeps its title.
    let host: RelayScreenHost

    /// Gives the terminal bytes to read, and returns what it sent back.
    let ask: ([UInt8]) -> [UInt8]

    /// Brings the terminal to ground, and builds its paint.
    func paint() -> RelayPaint {
        _ = ask(Self.ground)

        // The terminal is between sequences now, so it can be asked.
        let modes = RelayModes(asking: ask)
        let normal = terminal.contentSnapshot(region: .all, buffer: .normal)
        let alternate = normal.inputState.isAlternateBuffer ? terminal.contentSnapshot(region: .all, buffer: .alt) : nil
        let normalText = normal.withoutColors.ansiRepresentation()
        let alternateText = alternate?.withoutColors.ansiRepresentation()

        var steps: [RelayPaintStep] = []
        var text = String(decoding: Self.ground, as: UTF8.self) + normalText

        if let alternate, let alternateText {
            text += Self.cursorPosition(row: normal.cursorScreenRow, column: normal.cursorColumn)

            // The screen behind the program still has the size the window had before.
            if normal.dimensions != alternate.dimensions {
                steps.append(Self.step(text, at: normal.dimensions))
                text = ""
            }

            // Saves the cursor behind the program, as a program that enters does.
            text += "\u{1B}[?1049h\u{1B}[H" + alternateText
        }

        text += colors(of: normal)
        text += state(modes: modes, shown: alternate ?? normal)
        text += status

        steps.append(Self.step(text, at: (alternate ?? normal).dimensions))

        return RelayPaint(
            steps: steps,
            title: host.title,
            programStatus: host.programStatus,
            isShowingAlternateScreen: alternate != nil,
            fingerprint: ScreenFingerprint(
                normal: normal,
                normalText: normalText,
                alternate: alternate,
                alternateText: alternateText
            ),
            // A terminal that read two steps has brought the screen behind the program
            // to the terminal's size already, and the headless one has not.
            uncompared: steps.count > 1 ? [.screen] : []
        )
    }

    private static func step(_ text: String, at size: TerminalDimensions) -> RelayPaintStep {
        RelayPaintStep(cols: size.cols, rows: size.rows, bytes: Array(text.utf8))
    }

    /// `CUP`: moves the cursor to a row and a column, both counted from 0 here.
    static func cursorPosition(row: Int, column: Int) -> String {
        "\u{1B}[\(max(row, 0) + 1);\(max(column, 0) + 1)H"
    }
}
