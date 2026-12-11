//
//  RelayPaintStateTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The paint of what SwiftTerm keeps besides the cells, the colors and the modes: the
/// character sets, the tab stops, the kitty keyboard flags of both screens, and the
/// screen that is not shown, each read and set as the terminal has it.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
struct RelayPaintStateTests {
    // MARK: Character sets and tab stops

    /// Line drawing with the DEC graphics set goes on drawing lines (#96).
    @Test func characterSetInUseComesOver() {
        let (source, fresh) = painted("\u{1B}(0lqqk\r\n")

        expectSame(source, fresh, after: "q")
        #expect(fresh.screen.contains("┌──┐\r\n─"))
    }

    @Test func characterSetsDesignatedAndShiftedComeOver() {
        let (source, fresh) = painted("\u{1B})0\u{1B}*A\u{1B}+0\u{0E}")

        expectSame(source, fresh, after: "q\u{0F}q\u{1B}n#\u{1B}oq")
        #expect(fresh.screen.contains("─q£─"))
    }

    /// `DECRC` brings back the set in use, and the paint has it in use too.
    @Test func characterSetBroughtBackByARestoreComesOver() {
        let (source, fresh) = painted("\u{1B}(0\u{1B}7\u{1B}(B\u{1B}8")

        expectSame(source, fresh, after: "q")
        #expect(fresh.screen.contains("─"))
    }

    /// Tab stops a program set stay where it set them (#96).
    @Test func tabStopsAProgramSetComeOver() {
        let (source, fresh) = painted("\u{1B}[3g\u{1B}[1;11H\u{1B}H\u{1B}[1;21H\u{1B}H\u{1B}[H")

        expectSame(source, fresh, after: "a\tb\tc")
        #expect(fresh.cursor == "21,0")
    }

    @Test func clearedTabStopsComeOver() {
        let (source, fresh) = painted("\u{1B}[3g")

        expectSame(source, fresh, after: "a\tb")
        #expect(fresh.cursor == "79,0")
    }

    /// A terminal with nothing of this set paints none of it.
    @Test func terminalThatWasJustMadePaintsNoCharacterSetsTabStopsOrFlags() {
        let paint = ViewlessTerminal().paintText()

        #expect(!paint.contains("\u{1B}("))
        #expect(!paint.contains("\u{1B}[3g"))
        #expect(!paint.contains("\u{1B}[="))
        #expect(!paint.contains("\u{1B}[>"))
        #expect(!paint.contains("\u{1B}[?47h"))
    }

    // MARK: The kitty keyboard flags

    /// The flags under the ones in force come over too: the program's pop finds them.
    @Test func kittyKeyboardFlagStackComesOver() {
        let (source, fresh) = painted("\u{1B}[=2;1u\u{1B}[>1u\u{1B}[>5u")

        expectSame(source, fresh, after: "\u{1B}[<u")
        #expect(fresh.feed("\u{1B}[?u") == "\u{1B}[?1u")
        expectSame(source, fresh, after: "\u{1B}[<u")
        #expect(fresh.feed("\u{1B}[?u") == "\u{1B}[?2u")
    }

    /// Each screen has its flags: those of the screen behind a program come back when
    /// the program leaves, and those a program left on its screen when it enters again.
    @Test func kittyKeyboardFlagsOfBothScreensComeOver() {
        let (source, fresh) = painted("\u{1B}[>3u\u{1B}[?1049h\u{1B}[>8u")

        expectSame(source, fresh, after: "\u{1B}[?1049l")
        #expect(fresh.feed("\u{1B}[?u") == "\u{1B}[?3u")

        let (left, painted) = painted("\u{1B}[?1049h\u{1B}[>8u\u{1B}[?1049l")

        expectSame(left, painted, after: "\u{1B}[?1049h")
        #expect(painted.feed("\u{1B}[?u") == "\u{1B}[?8u")
    }

    // MARK: The screen that is not shown

    /// Leaving a full-screen program brings back the screen behind it with its cursor,
    /// margins, pen and character set as the program found them (#96).
    @Test func screenBehindAFullScreenProgramComesBackWithWhatItKept() {
        let before = "one\r\ntwo\u{1B}[2;20r\u{1B}(0\u{1B}[1;31m\u{1B}[4;7H"
        let (source, fresh) = painted(before + "\u{1B}[?1049h\u{1B}[2J\u{1B}[0m\u{1B}(B\u{1B}[3;5r\u{1B}[Hvim")

        expectSame(source, fresh, after: "\u{1B}[?1049lq")
        #expect(fresh.screen.contains("─"))
        expectSame(source, fresh, after: "\u{1B}[30;1Hscrolls\nwithin")
    }

    /// What a program saved with `DECSC` on the screen behind, and the origin mode it
    /// saved, come back with `DECRC` there.
    @Test func cursorSavedOnTheScreenBehindWithOriginModeComesBack() {
        let before = "\u{1B}[5;15r\u{1B}[?6h\u{1B}[2;3H\u{1B}7\u{1B}[?6l"
        let (source, fresh) = painted(before + "\u{1B}[?47h\u{1B}[Hvim")

        expectSame(source, fresh, after: "\u{1B}[?47l\u{1B}8\u{1B}[Hhome")
        #expect(fresh.cursor == "4,4")
    }

    /// The cursor a program saved on its own screen comes back when it enters again
    /// and restores it, also after the screen was left.
    @Test func cursorSavedOnTheProgramsScreenComesBackWhenItEntersAgain() {
        let (source, fresh) = painted("\u{1B}[?1049h\u{1B}[7;9H\u{1B}[4m\u{1B}7\u{1B}[?1049l$ ")

        expectSame(source, fresh, after: "\u{1B}[?1049h\u{1B}8x")
        #expect(fresh.cursor == "9,6")
    }

    /// A saved cursor that waited to wrap waits again after `DECRC`.
    @Test func savedCursorThatWaitedToWrapWaitsAgain() {
        let (source, fresh) = painted(String(repeating: "w", count: 40) + "\u{1B}7\u{1B}[5;5H", cols: 40, rows: 10)

        expectSame(source, fresh, after: "\u{1B}8next")
        #expect(fresh.cursor == "4,1")
    }

    /// The character set and protection `DECSC` saved come back with `DECRC`.
    @Test func characterSetAndProtectionASaveKeptComeBack() {
        let (source, fresh) = painted("\u{1B}(0\u{1B}[1\"q\u{1B}7\u{1B}(B\u{1B}[0\"q\u{1B}[3;1H")

        expectSame(source, fresh, after: "q\u{1B}8q")
        #expect(fresh.screen.contains("─"))
    }

    // MARK: Margins and wrapping on a screen

    /// A cursor saved while it waited on the right margin waits there again after
    /// `DECRC`: the margins are set before its cell is written again.
    @Test func savedCursorThatWaitedOnTheRightMarginWaitsAgain() {
        let (source, fresh) = painted("\u{1B}[?69h\u{1B}[5;20s\u{1B}[2;5H" + String(repeating: "m", count: 16) + "\u{1B}7\u{1B}[8;1H")

        #expect(source.terminal.restorableState().normal.savedCursor.pendingWrap)
        expectSame(source, fresh, after: "\u{1B}8next")
    }

    /// A cursor in the last column, right of the right margin, waits at the screen's
    /// edge, not at the margin.
    @Test func cursorRightOfTheRightMarginWaitsAtTheEdge() {
        let (source, fresh) = painted("\u{1B}[?69h\u{1B}[5;20s\u{1B}[3;40Hz", cols: 40, rows: 10)

        #expect(source.terminal.restorableState().pendingWrap)
        expectSame(source, fresh, after: "next")
    }

    /// Writing a cell again with wrapping off, for a cursor saved on the screen behind
    /// a program, leaves wrapping on for the program's rows that follow.
    @Test func cellWrittenAgainWithWrappingOffLeavesWrappingOnForTheProgramsRows() {
        let behind = "\u{1B}[?7l" + String(repeating: "w", count: 40) + "\u{1B}7\u{1B}[?7h"
        let program = "\u{1B}[?1049h" + String(repeating: "long ", count: 12) + "\u{1B}[?7l"
        let (source, fresh) = painted(behind + program, cols: 40, rows: 10)

        #expect(source.terminal.restorableState().normal.savedCursor.pendingWrap)
        #expect(source.paintText().contains("\u{1B}7\u{1B}[?7h"))
        expectSame(source, fresh, after: "\u{1B}[?1049l\u{1B}[?7h\u{1B}8x")
    }

    /// A program's screen left with `?47l` keeps its rows and margins, and shows them
    /// again when a program enters it with `?47h`.
    @Test func programsScreenLeftWithoutClearingComesBackWithItsRowsAndMargins() {
        let (source, fresh) = painted("\u{1B}[?47h\u{1B}[3;8rleft here\u{1B}[?47l$ ")

        expectSame(source, fresh, after: "\u{1B}[?47h\u{1B}[8;1H\nscrolls")
        #expect(fresh.alternateScreen.contains("left here"))
    }

    /// Tab stops of the screen behind a program grow with it, as SwiftTerm grows them,
    /// when the window got wider while the program ran.
    @Test func tabStopsOfTheScreenBehindGrowWithIt() {
        let source = ViewlessTerminal(cols: 40, rows: 10)

        source.feed("\u{1B}[3g\u{1B}[1;11H\u{1B}H\u{1B}[1;21H\u{1B}H\u{1B}[H\u{1B}[?1049h")
        source.terminal.resize(cols: 60, rows: 10)

        let fresh = ViewlessTerminal.painted(with: source.paint())

        expectSame(source, fresh, after: "\u{1B}[?1049l\r\ta\tb\tc\td\te")
        #expect(source.terminal.restorableState().normal.tabStops == [10, 20, 28, 36, 44, 52])
    }
}
