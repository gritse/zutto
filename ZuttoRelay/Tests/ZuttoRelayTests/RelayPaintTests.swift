//
//  RelayPaintTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The paint, on real SwiftTerm terminals: one terminal reads what a program printed, a
/// fresh one reads the first one's paint, and the two have to be where each other is.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
struct RelayPaintTests {
    /// A terminal that read `text`, and a fresh one that read the first one's paint.
    private func painted(_ text: String, cols: Int = 80, rows: Int = 24) -> (source: ViewlessTerminal, fresh: ViewlessTerminal) {
        let source = ViewlessTerminal(cols: cols, rows: rows)

        source.feed(text)

        return (source, .painted(with: source.paint()))
    }

    /// Both terminals read `text`, and have to end up the same.
    private func expectSame(
        _ source: ViewlessTerminal,
        _ fresh: ViewlessTerminal,
        after text: String = "",
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        source.feed(text)
        fresh.feed(text)

        #expect(fresh.screen == source.screen, sourceLocation: sourceLocation)
        #expect(fresh.alternateScreen == source.alternateScreen, sourceLocation: sourceLocation)
        #expect(fresh.cursor == source.cursor, sourceLocation: sourceLocation)
        #expect(fresh.inputState == source.inputState, sourceLocation: sourceLocation)
        #expect(fresh.restorableState == source.restorableState, sourceLocation: sourceLocation)
        #expect(fresh.answers == source.answers, sourceLocation: sourceLocation)
        #expect(fresh.fingerprint == source.fingerprint, sourceLocation: sourceLocation)
    }

    // MARK: Ground

    /// `SUB` takes a parser out of any sequence, and `ESC \` makes it drop half a
    /// character. Both do nothing to a terminal that is between sequences.
    @Test func paintStartsWithWhatBringsAParserToGround() {
        let terminal = ViewlessTerminal()

        #expect(terminal.paint().steps.first?.bytes.prefix(3) == [0x1A, 0x1B, 0x5C])
    }

    @Test func terminalInTheMiddleOfASequenceIsBroughtOutOfIt() {
        let source = ViewlessTerminal()

        source.feed("before\u{1B}]2;half a tit")

        let fresh = ViewlessTerminal.painted(with: source.paint())

        expectSame(source, fresh, after: "le\u{07} after")
        #expect(source.host.title == nil)
    }

    @Test func halfACharacterIsDroppedInBoth() {
        let source = ViewlessTerminal()

        source.feed(Array("caf".utf8) + [0xC3])

        let fresh = ViewlessTerminal.painted(with: source.paint())

        source.feed([0xA9] + Array(" au lait".utf8))
        fresh.feed([0xA9] + Array(" au lait".utf8))

        expectSame(source, fresh)
    }

    // MARK: The scrollback and the screen

    @Test func scrollbackAndScreenComeOverWithColorsWideCharactersAndWrappedLines() {
        var text = ""

        for line in 1...60 {
            text += "\u{1B}[3\(line % 8)mline \(line)\u{1B}[0m \u{1B}[1;4;38;5;208mbold\u{1B}[0m \u{1B}[48;2;10;20;30m日本 👍\u{1B}[0m\r\n"
        }

        text += String(repeating: "wrapped ", count: 30) + "\r\n$ "

        let (source, fresh) = painted(text)

        expectSame(source, fresh)
        #expect(source.screen.contains("line 1\u{1B}"))
    }

    /// The wrap is told by how the rows reflow, which a terminal does line by line.
    @Test func wrappedLineIsStillOneLineAfterTheWindowGotWider() {
        let (source, fresh) = painted(String(repeating: "0123456789", count: 15) + "\r\nnext", cols: 40, rows: 10)

        source.terminal.resize(cols: 60, rows: 10)
        fresh.terminal.resize(cols: 60, rows: 10)

        expectSame(source, fresh)
    }

    @Test func emptyTerminalPaintsAnEmptyTerminal() {
        let (source, fresh) = painted("")

        expectSame(source, fresh)
    }

    // MARK: The full-screen program

    @Test func screenOfAFullScreenProgramComesOverWithTheScreenBehindIt() {
        let (source, fresh) = painted("one\r\ntwo\r\n$ vim\u{1B}[?1049h\u{1B}[2J\u{1B}[5;10Hedit\u{1B}[7mstatus\u{1B}[0m")

        expectSame(source, fresh)
        #expect(source.terminal.isCurrentBufferAlternate)
        #expect(fresh.terminal.isCurrentBufferAlternate)
    }

    /// The program gives the terminal back: the screen from before is there, and the
    /// cursor where it was when the program took the terminal.
    @Test func screenBehindAFullScreenProgramIsBackWithItsCursorWhenTheProgramLeaves() {
        let (source, fresh) = painted("one\r\ntwo\r\n$ vim\u{1B}[?1049h\u{1B}[2J\u{1B}[5;10Hedit")

        expectSame(source, fresh, after: "\u{1B}[?1049l")
        #expect(fresh.cursor == "5,2")
    }

    /// SwiftTerm leaves the screen behind a full-screen program at the size it had, so
    /// the paint has a step at that size and one at the terminal's.
    @Test func screenBehindAFullScreenProgramIsPaintedAtItsOwnSizeAfterAResize() {
        let source = ViewlessTerminal(cols: 40, rows: 10)

        source.feed(String(repeating: "0123456789", count: 9) + "\r\n$ vim\u{1B}[?1049h\u{1B}[2Jedit")
        source.terminal.resize(cols: 60, rows: 12)

        let paint = source.paint()
        let fresh = ViewlessTerminal.painted(with: paint)

        #expect(paint.steps.map(\.cols) == [40, 60])
        #expect(paint.steps.map(\.rows) == [10, 12])
        #expect(paint.size == (60, 12))

        // The fresh terminal has the screen behind the program at the new size
        // already, so the two are not expected to agree in it yet.
        #expect(paint.uncompared == [.screen])
        #expect(fresh.alternateScreen == source.alternateScreen)

        // Once the program leaves, the screen behind it has the new size in both.
        expectSame(source, fresh, after: "\u{1B}[?1049l")
    }

    // MARK: Colors

    @Test func colorsAProgramSetComeOver() {
        let (source, fresh) = painted("\u{1B}]10;#112233\u{07}\u{1B}]11;#445566\u{07}\u{1B}]4;1;#778899\u{07}\u{1B}]12;#ff8800\u{07}")
        let questions = "\u{1B}]10;?\u{07}\u{1B}]11;?\u{07}\u{1B}]4;1;?\u{07}\u{1B}]4;200;?\u{07}\u{1B}]12;?\u{07}"

        #expect(fresh.feed(questions) == source.feed(questions))
        #expect(fresh.feed("\u{1B}]11;?\u{07}") == "\u{1B}]11;rgb:4444/5555/6666\u{1B}\\")
        expectSame(source, fresh)
    }

    /// A cursor color nobody set is not in the paint: the window draws its own.
    @Test func cursorColorIsOnlyPaintedWhenAProgramSetIt() {
        #expect(!ViewlessTerminal().paintText().contains("\u{1B}]12;"))
    }

    // MARK: Margins

    @Test func scrollRegionComesOver() {
        let (source, fresh) = painted("\u{1B}[3;10r")

        expectSame(source, fresh, after: "\u{1B}[10;1Hlast\nscrolled\nagain")
        #expect(fresh.feed("\u{1B}P$qr\u{1B}\\") == "\u{1B}P1$r3;10r\u{1B}\\")
    }

    @Test func leftAndRightMarginsComeOver() {
        let (source, fresh) = painted("\u{1B}[?69h\u{1B}[5;20s")

        expectSame(source, fresh, after: "\u{1B}[2;5H" + String(repeating: "margin ", count: 6))
        #expect(fresh.feed("\u{1B}P$qs\u{1B}\\") == "\u{1B}P1$r5;20s\u{1B}\\")
    }

    // MARK: Modes

    @Test(arguments: [
        "\u{1B}[?1h", "\u{1B}[?5h", "\u{1B}[?6h", "\u{1B}[?7l", "\u{1B}[?9h", "\u{1B}[?12h", "\u{1B}[?25l", "\u{1B}[?45h",
        "\u{1B}[?66h", "\u{1B}=", "\u{1B}[?67h", "\u{1B}[?69h", "\u{1B}[?95h", "\u{1B}[?1000h", "\u{1B}[?1002h",
        "\u{1B}[?1003h", "\u{1B}[?1004h", "\u{1B}[?1005h", "\u{1B}[?1006h", "\u{1B}[?1007l", "\u{1B}[?1015h",
        "\u{1B}[?1016h", "\u{1B}[?1045h", "\u{1B}[?2004h", "\u{1B}[?2031h", "\u{1B}[?2033h", "\u{1B}[?2048h",
        "\u{1B}[4h", "\u{1B}[20h", "\u{1B}[?1000h\u{1B}[?1006h", "\u{1B}[?1003h\u{1B}[?1016h\u{1B}[?1004h",
    ])
    func modeAProgramSetComesOver(sequence: String) {
        let pristine = ViewlessTerminal().answers
        let (source, fresh) = painted(sequence)

        expectSame(source, fresh)
        #expect(fresh.answers == source.answers)

        // The mode is one a terminal tells: the test would say nothing otherwise.
        if sequence != "\u{1B}=" {
            #expect(source.answers != pristine)
        }
    }

    /// A mode nobody touched stays as the window's terminal has it: the blinking of the
    /// cursor and its shape are the person's settings there.
    @Test func terminalThatWasJustMadePaintsNoModes() {
        let terminal = ViewlessTerminal()
        let modes = RelayModes { terminal.feed($0) }
        let paint = terminal.paintText()

        #expect(modes == RelayModes.pristine)
        #expect(modes.sequences.isEmpty)
        #expect(!paint.contains("\u{1B}[?"))
        #expect(!paint.contains(" q"))
    }

    /// Setting 1002 and then resetting 1000 would turn the mouse off. A mode that is
    /// reset in a new terminal too is left alone.
    @Test func mouseModesThatAreOffAreNotResetAfterTheOneThatIsOn() {
        let source = ViewlessTerminal()

        source.feed("\u{1B}[?1002h\u{1B}[?1006h")

        let paint = source.paintText()

        #expect(paint.contains("\u{1B}[?1002h"))
        #expect(paint.contains("\u{1B}[?1006h"))
        #expect(!paint.contains("\u{1B}[?1000l"))
        #expect(!paint.contains("\u{1B}[?1003l"))
        #expect(!paint.contains("\u{1B}[?1005l"))
    }

    /// Mode 2026 holds the display back until the program ends its frame. A fresh
    /// terminal that was told so would show nothing until then.
    @Test func synchronizedOutputIsNotPainted() {
        let source = ViewlessTerminal()

        source.feed("\u{1B}[?2026h")

        #expect(!source.paintText().contains("2026"))
    }

    @Test func kittyKeyboardFlagsComeOver() {
        let (source, fresh) = painted("\u{1B}[>5u")

        #expect(fresh.feed("\u{1B}[?u") == "\u{1B}[?5u")
        expectSame(source, fresh)

        // The program takes its flags back.
        expectSame(source, fresh, after: "\u{1B}[<u")
        #expect(fresh.feed("\u{1B}[?u") == "\u{1B}[?0u")
    }

    @Test func cursorShapeAProgramSetComesOver() {
        let (source, fresh) = painted("\u{1B}[4 q")

        #expect(fresh.feed("\u{1B}P$q q\u{1B}\\") == "\u{1B}P1$r4 q\u{1B}\\")
        expectSame(source, fresh)
    }

    // MARK: What the terminal learned

    @Test func titleDirectoryAndStatusComeOver() {
        let status = "\u{1B}]7501;state=blocked:kind=permission:app=test:title=dGl0bGU=:msg=bWVzc2FnZQ==\u{07}"
        let task = "\u{1B}]7501;id=task:state=working:progress=40\u{07}"
        let (source, fresh) = painted("\u{1B}]2;build ✓\u{07}\u{1B}]7;file://host/tmp/a%20b\u{07}" + status + task)

        #expect(fresh.host.title == "build ✓")
        #expect(fresh.terminal.hostCurrentDirectory == source.terminal.hostCurrentDirectory)
        #expect(fresh.terminal.hostCurrentDirectory != nil)
        #expect(fresh.host.programStatus == source.host.programStatus)
        #expect(fresh.host.programStatus.map(\.id) == ["", "task"])
        #expect(fresh.terminal.programStatusRecords == source.terminal.programStatusRecords)
        #expect(fresh.terminal.programStatusRecords.first?.message == "message")
        #expect(fresh.terminal.programStatusRecords.last?.progress == 40)
        expectSame(source, fresh)
    }

    /// What the session tells the window as it changes comes with the paint as it is,
    /// for a window that knows nothing of the session.
    @Test func paintSaysWhatTheSessionWouldHaveToldAlong() {
        let source = ViewlessTerminal()

        source.feed("\u{1B}]2;build\u{07}\u{1B}]7501;state=done:app=test\u{07}\u{1B}[?1049h")

        let paint = source.paint()

        #expect(paint.title == "build")
        #expect(paint.programStatus == [RelayProgramStatus(id: "", state: .done, app: "test")])
        #expect(paint.isShowingAlternateScreen)
        #expect(paint.uncompared.isEmpty)
    }

    @Test func paintOfATerminalThatWasJustMadeSaysThatNothingWasTold() {
        let paint = ViewlessTerminal().paint()

        #expect(paint.title == nil)
        #expect(paint.programStatus.isEmpty)
        #expect(!paint.isShowingAlternateScreen)
    }

    @Test func terminalWithoutATitleOrAStatusPaintsNone() {
        let paint = ViewlessTerminal().paintText()

        #expect(!paint.contains("\u{1B}]2;"))
        #expect(!paint.contains("\u{1B}]7;"))
        #expect(!paint.contains("\u{1B}]7501;"))
    }

    // MARK: The cursor and the pen

    @Test func cursorAndPenComeOver() {
        let (source, fresh) = painted("text\u{1B}[7;13H\u{1B}[1;3;38;2;1;2;3;48;5;17m")

        #expect(fresh.cursor == "12,6")
        expectSame(source, fresh, after: "written with the pen")
    }

    /// With origin mode the cursor's place counts from the margins.
    @Test func cursorIsWhereItWasWhenItsPlaceCountsFromTheMargins() {
        let (source, fresh) = painted("\u{1B}[5;15r\u{1B}[?69h\u{1B}[10;40s\u{1B}[?6h\u{1B}[3;4H")

        #expect(fresh.cursor == "12,6")
        expectSame(source, fresh, after: "x\u{1B}[H")
        #expect(fresh.cursor == "9,4")
    }

    /// A place that counts from the margins cannot be outside them, and the cursor
    /// can: setting origin mode leaves it where it is. So it is placed first.
    @Test func cursorOutsideTheMarginsStaysThereWithOriginMode() {
        let (source, fresh) = painted("\u{1B}[5;15r\u{1B}[2;3H\u{1B}[?6h")

        #expect(source.cursor == "2,1")
        #expect(fresh.cursor == "2,1")
        expectSame(source, fresh, after: "x")
    }

    /// After a character in the last column the cursor stays there, and the next
    /// character goes to the next line.
    @Test func cursorThatWaitsToWrapWaitsInTheFreshTerminalToo() {
        let (source, fresh) = painted(String(repeating: "a", count: 40), cols: 40, rows: 10)

        #expect(fresh.cursor == "39,0")
        expectSame(source, fresh, after: "b")
        #expect(fresh.cursor == "1,1")
    }

    @Test func cursorThatWaitsToWrapAfterAWideCharacterWaitsToo() {
        let (source, fresh) = painted(String(repeating: "a", count: 38) + "日", cols: 40, rows: 10)

        expectSame(source, fresh, after: "b")
        #expect(fresh.cursor == "1,1")
    }

    /// A cursor that was moved to the last column over an empty cell does not wait.
    @Test func cursorInTheLastColumnOfAnEmptyRowDoesNotWait() {
        let (source, fresh) = painted("\u{1B}[3;40H", cols: 40, rows: 10)

        expectSame(source, fresh, after: "b")
        #expect(fresh.cursor == "39,2")
    }

    /// A cursor that was moved onto the last cell of a full row does not wait: the next
    /// character replaces that cell in both (#95).
    @Test func cursorMovedOntoAWrittenLastCellDoesNotWait() {
        let (source, fresh) = painted(String(repeating: "a", count: 40) + "\u{1B}[1;40H", cols: 40, rows: 10)

        expectSame(source, fresh, after: "b")
        #expect(fresh.cursor == "39,0")
        #expect(fresh.screen.contains(String(repeating: "a", count: 39) + "b"))
    }

    /// With the left and right margins set, the cursor waits on the right margin.
    @Test func cursorThatWaitsOnTheRightMarginWaitsToo() {
        let (source, fresh) = painted("\u{1B}[?69h\u{1B}[5;20s\u{1B}[3;5H" + String(repeating: "m", count: 16), cols: 40, rows: 10)

        #expect(source.terminal.restorableState().pendingWrap)
        expectSame(source, fresh, after: "next")
    }

    /// A heart with `U+FE0F` is narrow only in the last column with wrapping turned
    /// off. It is written again with wrapping off, as it was written, and the cursor
    /// waits after it as it did.
    @Test func lastCellThatIsNarrowWithoutWrappingIsWrittenAgainWithoutWrapping() {
        let (source, fresh) = painted("\u{1B}[?7l" + String(repeating: "a", count: 39) + "\u{2764}\u{FE0F}", cols: 40, rows: 10)

        let last = source.terminal.contentSnapshot(region: .all).rows.first?.cells.last

        #expect(last?.text == "\u{2764}\u{FE0F}")
        #expect(last?.width == 1)
        #expect(source.cursor == "39,0")
        #expect(fresh.screen == source.screen)
        #expect(fresh.cursor == source.cursor)
        #expect(source.paintText().contains("\u{1B}[?7l\u{1B}[1;40H"))
        expectSame(source, fresh, after: "b")
    }

    /// The screen of a full-screen program does not reflow. After the window got
    /// narrower it can hold a wide character cut in two by the edge, which the rows
    /// have as a blank cell. Written again it would not fit, and would wrap.
    @Test func wideCharacterCutByTheEdgeIsNotWrittenAgain() {
        let source = ViewlessTerminal(cols: 40, rows: 10)

        source.feed("\u{1B}[?1049h" + String(repeating: "a", count: 38) + "日")
        source.terminal.resize(cols: 39, rows: 10)

        let cut = source.terminal.contentSnapshot(region: .all, buffer: .alt).rows.first?.cells.last
        let fresh = ViewlessTerminal.painted(with: source.paint())

        #expect(cut?.width == 2)
        #expect(source.cursor == "38,0")
        #expect(!source.paintText().contains("\u{1B}[1;39H\u{1B}[0m日"))
        #expect(fresh.cursor == source.cursor)

        // The fresh terminal has the row with a blank cell at its end, and nothing
        // went on to the next row.
        let rows = fresh.terminal.contentSnapshot(region: .all, buffer: .alt).rows.map(\.text)

        let written = rows.filter { !$0.isEmpty }

        #expect(written == [String(repeating: "a", count: 38)])
    }

    /// An accent on a letter takes no room: the cell is written again as it was, and
    /// the cursor waits.
    @Test func cursorThatWaitsAfterALetterWithAnAccentWaitsToo() {
        let (source, fresh) = painted(String(repeating: "a", count: 39) + "e\u{301}", cols: 40, rows: 10)

        #expect(source.paintText().contains("\u{1B}[1;40H\u{1B}[0me\u{301}"))
        expectSame(source, fresh, after: "b")
        #expect(fresh.cursor == "1,1")
    }

    @Test func savedCursorComesOverWithItsPen() {
        let (source, fresh) = painted("\u{1B}[5;7H\u{1B}[31;1m\u{1B}7\u{1B}[H\u{1B}[0mhome")

        expectSame(source, fresh, after: "\u{1B}8restored")
        #expect(fresh.cursor == "14,4")
    }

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
        #expect(fresh.screen.hasPrefix("\u{1B}[0m─q£─") || fresh.screen.contains("─q£─"))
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
        #expect(!paint.contains("u"))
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
}
