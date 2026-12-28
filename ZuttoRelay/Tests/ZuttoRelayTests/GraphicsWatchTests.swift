//
//  GraphicsWatchTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// What the splitter says of a program's pictures: whether one is unfinished in a
/// terminal that read everything handed on.
struct GraphicsWatchTests {
    /// Whether a picture is unfinished after `text`, read whole and cut after every byte.
    private func isUnfinished(after text: String) -> [Bool] {
        var whole = RelaySplitter()
        var cut = RelaySplitter()

        _ = whole.split(Array(text.utf8)[...])

        for byte in text.utf8 {
            _ = cut.split([byte])
        }

        return [whole.graphics.isPictureUnfinished, cut.graphics.isPictureUnfinished]
    }

    @Test(arguments: [
        ("\u{1B}_Ga=t,i=1,m=1;QUJD\u{1B}\\", true),
        ("\u{1B}_Gm=1,q=2;QUJD\u{1B}\\", true),
        ("\u{1B}_Ga=f,m=1;QUJD\u{07}", true),
        ("\u{1B}_Ga=t,i=1,m=1;QUJD\u{1B}\\text\r\n\u{1B}[31m日本\u{1B}]2;title\u{07}", true),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Gm=0;QUJD\u{1B}\\", false),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Gq=2;QUJD\u{1B}\\", false),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Ga=d\u{1B}\\", false),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Ga=d,m=1\u{1B}\\", true),
        ("\u{1B}_Ga=t,i=1;QUJD\u{1B}\\", false),
        ("\u{1B}_Ga=t,t=f,m=1;QUJD\u{1B}\\", false),
        ("\u{1B}_Ga=p,i=1\u{1B}\\", false),

        // No graphics command, and text that only looks like one.
        ("\u{1B}_Xm=1;QUJD\u{1B}\\", false),
        ("Gm=1;\u{1B}]2;Gm=1;\u{07}", false),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Xm=0;\u{1B}\\", true),
        ("\u{1B}_Ga=t,i=1;m=1,m=1;\u{1B}\\", false),

        // Cancelled by `CAN` or `SUB`: a terminal drops the command, and what was
        // unfinished before stays so.
        ("\u{1B}_Ga=t,m=1;QUJD\u{18}", false),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1A}", false),
        ("\u{1B}_Ga=t,m=1\u{18}", false),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Gm=0;QUJD\u{18}", true),
        ("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}_Gm=0\u{1A}", true),

        // A terminal passes over a control character, and refuses a blank.
        ("\u{1B}_Ga=t,\r\nm=1;QUJD\u{1B}\\", true),
        ("\u{1B}_Ga=t, m=1;QUJD\u{1B}\\", false),
        ("\u{1B}_Ga=t ,m=1;QUJD\u{1B}\\", false),
    ])
    func pictureIsUnfinishedWhileItsLastCommandSaysMore(text: String, expected: Bool) {
        #expect(isUnfinished(after: text) == [expected, expected])
    }

    /// A byte from 0x80 to 0x9F is no character, and a terminal keeps it as a part of the
    /// command, which it carries out at its end: the command counts, whatever became of
    /// the splitter's place in it.
    @Test(arguments: [0x80, 0x85, 0x9C, 0x9D, 0x9F] as [UInt8])
    func commandWithAControlOfOneByteInItCounts(byte: UInt8) {
        let first = Array("\u{1B}_Ga=t,m=1;QU".utf8) + [byte] + Array("JD\u{1B}\\".utf8)
        let last = Array("\u{1B}_Gm=0;QU".utf8) + [byte] + Array("JD\u{1B}\\".utf8)
        var splitter = RelaySplitter()

        _ = splitter.split(first[...])

        #expect(splitter.graphics.isPictureUnfinished)

        _ = splitter.split(last[...])

        #expect(!splitter.graphics.isPictureUnfinished)
    }

    /// A terminal that drops an unfinished picture at an erase has none after it, until
    /// the rest of the picture comes all the same, which begins one of its own. For any
    /// other one it stays unfinished.
    @Test(arguments: [true, false])
    func eraseEndsAnUnfinishedPictureWhereTheTerminalDropsIt(dropsAtAnErase: Bool) {
        var splitter = RelaySplitter()

        splitter.graphics.dropsAtAnErase = dropsAtAnErase
        _ = splitter.split(Array("\u{1B}_Ga=t,m=1;QUJD\u{1B}\\\u{1B}[H\u{1B}[2J".utf8)[...])

        #expect(splitter.graphics.isPictureUnfinished == !dropsAtAnErase)

        _ = splitter.split(Array("\u{1B}_Gm=1;QUJD\u{1B}\\".utf8)[...])

        #expect(splitter.graphics.isPictureUnfinished)
    }

    /// The place before an application command is marked only while that is asked, and
    /// exactly there, also when the command is cut from its first byte.
    @Test func applicationCommandIsMarkedRightBeforeIt() {
        let printed = Array("text\u{1B}_Ga=d\u{1B}\\more".utf8)
        var silent = RelaySplitter()
        var asked = RelaySplitter()

        asked.marksApplicationCommands = true

        #expect(silent.split(printed[...]) == [.output(printed)])
        #expect(asked.split(printed[...]) == [
            .output(Array("text".utf8)),
            .applicationCommand,
            .output(Array("\u{1B}_Ga=d\u{1B}\\more".utf8)),
        ])

        // `ESC` alone is kept back, and says nothing yet.
        #expect(asked.split(Array("a\u{1B}".utf8)[...]) == [.output(Array("a".utf8))])
        #expect(asked.split(Array("_G".utf8)[...]) == [.applicationCommand, .output(Array("\u{1B}_G".utf8))])
    }
}
