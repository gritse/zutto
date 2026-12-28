//
//  RelayPainter.swift
//  Zutto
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
/// 3. With a full-screen program: what the screen behind it keeps of its own (its saved
///    cursor, margins, tab stops and kitty keyboard flags), the switch to the program's
///    screen, and that screen. Without one: what the program's screen keeps, when a
///    program left something there, set on that screen in passing.
/// 4. The colors: the two default colors, the palette entries a program set, and the
///    cursor's color when a program set one.
/// 5. What the screen that is shown keeps of its own, the cursor and whether it waits
///    to wrap, the character sets and the pen (`RelayPainter+State.swift`).
/// 6. The modes that differ from a new terminal's (`RelayModes`).
/// 7. The title, the shell's directory and what programs report
///    (`RelayPainter+Status.swift`).
///
/// The rows come first because `ansiRepresentation()` writes them for a terminal that
/// wraps, has no margins, tab stops of its own or character sets, and neither inserts
/// nor counts from a margin.
///
/// What SwiftTerm keeps besides the cells, the colors and the modes is read from
/// `TerminalRestorableState`.
///
/// Pictures are not in the paint. Those of the kitty graphics protocol that placeholder
/// cells show follow it, for a window that takes them (`RelayScreen+Pictures.swift`).
/// The rest are lost: those placed at a position, those of the screen behind a
/// full-screen program, and Sixel and iTerm2 images.
///
/// Not in the paint either, and lost:
///
/// - A character still being joined: a skin-tone modifier or a zero-width joiner that
///   arrives right after the paint joins the character before it in the headless
///   terminal and stands alone in the fresh one.
/// - That the cursor waits to wrap on a cell that would not come out the same if it
///   were written again (`RelayPainter+Wrap.swift`), on a cell nothing was written to
///   (a switch to the program's screen keeps it waiting over a blank one), and on the
///   screen behind a full-screen program when it is not at the terminal's size.
/// - Left and right margins while their mode is reset, when the shown screen's saved
///   cursor was saved with the mode set: only a `DECRC` resets the mode and keeps them.
/// - Of the screen behind a full-screen program whose window was resized meanwhile:
///   where SwiftTerm moves its saved cursor when the program leaves, which can be
///   above the screen.
/// - After `DECRC` brought back a character set other than the one invoked, when the
///   saved cursor holds another set now or the cursor waits to wrap: which set is
///   designated to the invoked G0 to G3. The set in use comes over.
/// - Whether protection that is in force came from SPA rather than DECSCA, which
///   decides what an erase spares.
nonisolated struct RelayPainter {
    /// What brings any parser to ground and ends half a character it holds. `SUB`
    /// cancels every sequence, which `CAN` does not, and ends a character that is
    /// still arriving as U+FFFD, as any control or `ESC` does (SwiftTerm
    /// `1.99.6-hangar.8` on: `Terminal.finishIncompleteCharacter`). `ESC \` does
    /// nothing outside a string.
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
        let state = terminal.restorableState()
        let normal = terminal.contentSnapshot(region: .all, buffer: .normal)
        let alternate = normal.inputState.isAlternateBuffer ? terminal.contentSnapshot(region: .all, buffer: .alt) : nil
        let normalText = normal.withoutColors.ansiRepresentation()
        let alternateText = alternate?.withoutColors.ansiRepresentation()

        var steps: [RelayPaintStep] = []
        var text = String(decoding: Self.ground, as: UTF8.self) + normalText

        // What the paint sets on a screen that is not shown.
        var hidden = ""

        if let alternate, let alternateText {
            // The screen behind the program still has the size the window had before.
            let sameSize = normal.dimensions == alternate.dimensions

            if !sameSize {
                let saved = state.normal.savedCursor

                steps.append(Self.step(text + Self.cursorPosition(row: saved.y, column: saved.x), at: normal.dimensions))
                text = ""
            }

            // What the screen behind keeps, and the switch, which saves no cursor over
            // the one the screen behind saved.
            hidden = screen(
                state.normal,
                modes: modes,
                size: alternate.dimensions,
                ownSize: normal.dimensions,
                cells: normal,
                isAtSavedPlace: !sameSize
            )
            text += hidden + "\u{1B}[?47h\u{1B}[H" + alternateText
        } else {
            hidden = hiddenAlternateScreen(state.alternate, modes: modes, size: normal.dimensions)
            text += hidden
        }

        text += colors(of: normal)
        text += self.state(
            state,
            modes: modes,
            shown: alternate ?? normal,
            setsMarginMode: hidden.contains("\u{1B}[?\(RelayModes.marginMode)h")
        )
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

    /// What a program's screen that is not shown keeps, set on it in passing: entered
    /// with `?47h`, which saves no cursor. A program that left it with `?1049l` or
    /// `?1047l` left it cleared, which `?1047l` does again; one that left it with `?47l`
    /// left its rows there, which are painted, and it is left with `?47l` too. Nothing
    /// when it keeps nothing a terminal that was just made would not.
    private func hiddenAlternateScreen(_ alternate: TerminalRestorableState.Screen, modes: RelayModes, size: TerminalDimensions) -> String {
        let snapshot = terminal.contentSnapshot(region: .all, buffer: .alt)
        let isCleared = snapshot.rows.isEmpty

        let rows = isCleared ? "" : "\u{1B}[H" + snapshot.withoutColors.ansiRepresentation()
        let kept = screen(alternate, modes: modes, size: size, ownSize: size, cells: isCleared ? nil : snapshot, isCleared: isCleared)

        guard !rows.isEmpty || !kept.isEmpty else {
            return ""
        }

        return "\u{1B}[?47h" + rows + kept + (isCleared ? "\u{1B}[?1047l" : "\u{1B}[?47l")
    }

    /// `CUP`: moves the cursor to a row and a column, both counted from 0 here.
    static func cursorPosition(row: Int, column: Int) -> String {
        "\u{1B}[\(max(row, 0) + 1);\(max(column, 0) + 1)H"
    }
}
