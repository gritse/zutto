//
//  RelayScreenQuestionsTests.swift
//  HangarTests
//

import SwiftTerm
import Testing
@testable import Hangar

/// Which questions the headless terminal answers, and with what, and which go on to the
/// window. This is the table in `docs/server-research.md`, section 12.2: a test that
/// fails here after SwiftTerm was updated means the table has to be looked at again.
///
/// The screen has 100 columns and 33 rows of cells that are 16 by 36 pixels, a
/// foreground of `#a0b0c0`, a background of `#102030`, and `#cc0000` as its red.
struct RelayScreenQuestionsTests {
    private func screen() -> RelayScreen {
        var palette = Color.defaultInstalledColors

        palette[1] = Color(red8: 0xCC, green8: 0, blue8: 0)

        let screen = RelayScreen()

        screen.resize(to: TerminalSize(cols: 100, rows: 33, cellWidth: 16, cellHeight: 36))

        screen.restyle(WindowColors(
            foreground: Color(red8: 0xA0, green8: 0xB0, blue8: 0xC0),
            background: Color(red8: 0x10, green8: 0x20, blue8: 0x30),
            palette: palette
        ))

        return screen
    }

    private func read(_ text: String) -> (window: String, answers: String) {
        let (window, answers) = screen().read(Array(text.utf8)[...])

        return (String(decoding: window, as: UTF8.self), String(decoding: answers, as: UTF8.self))
    }

    @Test(arguments: [
        // Device attributes.
        ("\u{1B}[c", "\u{1B}[?65;4;1;2;6;21;22;17;28c"),
        ("\u{1B}[>c", "\u{1B}[>65;20;1c"),

        // Device status and the cursor position.
        ("\u{1B}[5n", "\u{1B}[0n"),
        ("\u{1B}[6n", "\u{1B}[1;1R"),
        ("\u{1B}[?6n", "\u{1B}[?1;1;1R"),
        ("\u{1B}[?996n", "\u{1B}[?997;1n"),

        // Colors, from what the window knows.
        ("\u{1B}]10;?\u{07}", "\u{1B}]10;rgb:a0a0/b0b0/c0c0\u{1B}\\"),
        ("\u{1B}]11;?\u{07}", "\u{1B}]11;rgb:1010/2020/3030\u{1B}\\"),
        ("\u{1B}]11;?\u{1B}\\", "\u{1B}]11;rgb:1010/2020/3030\u{1B}\\"),
        ("\u{1B}]12;?\u{07}", "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\"),
        ("\u{1B}]4;1;?\u{07}", "\u{1B}]4;1;rgb:cccc/0000/0000\u{1B}\\"),

        // The kitty keyboard protocol, and modes.
        ("\u{1B}[?u", "\u{1B}[?0u"),
        ("\u{1B}[?2026$p", "\u{1B}[?2026;2$y"),
        ("\u{1B}[?2004$p", "\u{1B}[?2004;2$y"),
        ("\u{1B}[?9999$p", "\u{1B}[?9999;0$y"),

        // The window's size, in pixels and in cells.
        ("\u{1B}[14t", "\u{1B}[4;1188;1600t"),
        ("\u{1B}[16t", "\u{1B}[6;36;16t"),
        ("\u{1B}[18t", "\u{1B}[8;33;100t"),

        // Terminfo capabilities and settings.
        ("\u{1B}P+q544e\u{1B}\\", "\u{1B}P1+r544E=787465726D2D323536636F6C6F72\u{1B}\\"),
        ("\u{1B}P+q524742\u{1B}\\", "\u{1B}P1+r524742=38\u{1B}\\"),
        ("\u{1B}P$qm\u{1B}\\", "\u{1B}P1$r0m\u{1B}\\"),

        // The status protocol, which is answered with the terminator it was asked with.
        ("\u{1B}]7501;?\u{07}", "\u{1B}]7501;?\u{07}"),
        ("\u{1B}]7501;?\u{1B}\\", "\u{1B}]7501;?\u{1B}\\"),
    ])
    func headlessTerminalAnswers(question: String, answer: String) {
        let (window, answers) = read(question)

        #expect(answers == answer)
        #expect(window == "\u{1B}\\")
    }

    /// The answer names the SwiftTerm commit, which changes with each update.
    @Test func headlessTerminalSaysWhichTerminalItIs() {
        let (window, answers) = read("\u{1B}[>q")

        #expect(answers.hasPrefix("\u{1B}P>|SwiftTerm"))
        #expect(window == "\u{1B}\\")
    }

    @Test(arguments: [
        // A clipboard read. SwiftTerm asks its host, and a headless terminal has none.
        "\u{1B}]52;c;?\u{07}",

        // A terminfo capability SwiftTerm does not know.
        "\u{1B}P+q7a7a7a\u{1B}\\",

        // Tertiary device attributes, which SwiftTerm does not answer.
        "\u{1B}[=c",

        // An image. It is not looked at for questions at all.
        "\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\",

        // A checksum of a part of the screen, DECRQCRA, which ends in none of the
        // bytes that mark a question.
        "\u{1B}[1;1;1;1;1;1*y",
    ])
    func questionGoesOnToTheWindow(question: String) {
        let (window, answers) = read(question)

        #expect(window == question)
        #expect(answers.isEmpty)
    }
}
