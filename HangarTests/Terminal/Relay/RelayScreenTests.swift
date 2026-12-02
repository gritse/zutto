//
//  RelayScreenTests.swift
//  HangarTests
//

import SwiftTerm
import Testing
@testable import Hangar

/// The screen is tested against a real headless SwiftTerm terminal, as herdr-core tests
/// its relay against a real ghostty-vt one. Escape sequences are written with `\u{1B}`
/// for `ESC` and `\u{07}` for `BEL`.
struct RelayScreenTests {
    /// What a window with a dark blue theme and a Retina display knows.
    private static let facts = WindowFacts(
        foreground: Color(red8: 0xA0, green8: 0xB0, blue8: 0xC0),
        background: Color(red8: 0x10, green8: 0x20, blue8: 0x30),
        palette: paletteWithRed,
        cellWidth: 16,
        cellHeight: 36
    )

    private static var paletteWithRed: [Color] {
        var colors = Color.defaultInstalledColors

        colors[1] = Color(red8: 0xCC, green8: 0, blue8: 0)

        return colors
    }

    /// What the window gets where a question was answered: `ST`, which does nothing.
    private static let kept = "\u{1B}\\"

    /// A screen of 100 columns and 33 rows that was told `facts`.
    private func screen() -> RelayScreen {
        let screen = RelayScreen(cols: 100, rows: 33)

        screen.apply(Self.facts)

        return screen
    }

    private func read(_ text: String, on screen: RelayScreen) -> (window: String, answers: String) {
        let (window, answers) = screen.read(Array(text.utf8)[...])

        return (String(decoding: window, as: UTF8.self), String(decoding: answers, as: UTF8.self))
    }

    private func readBytewise(_ text: String, on screen: RelayScreen) -> (window: String, answers: String) {
        var window = ""
        var answers = ""

        for byte in text.utf8 {
            let (more, answered) = screen.read([byte][...])

            window += String(decoding: more, as: UTF8.self)
            answers += String(decoding: answered, as: UTF8.self)
        }

        return (window, answers)
    }

    // MARK: Questions and what is left for the window

    /// herdr-core's `strips_only_the_queries_the_screen_answered`. SwiftTerm answers
    /// device attributes, the background color and the cursor position, and has no
    /// answer to a terminfo capability it does not know. The title is not a question.
    @Test(arguments: [false, true])
    func onlyTheQuestionsTheScreenAnsweredAreKeptFromTheWindow(bytewise: Bool) {
        let screen = RelayScreen()
        let unknown = "\u{1B}P+q7a7a7a\u{1B}\\"
        let input = "hi \u{1B}[31mred\u{1B}[0m \u{1B}[c\u{1B}]11;?\u{07}\u{1B}[6n\(unknown)\u{1B}]2;title\u{07} end"

        let (window, answers) = bytewise ? readBytewise(input, on: screen) : read(input, on: screen)

        #expect(window == "hi \u{1B}[31mred\u{1B}[0m \(Self.kept)\(Self.kept)\(Self.kept)\(unknown)\u{1B}]2;title\u{07} end")
        #expect(answers.hasPrefix("\u{1B}[?65;"))
        #expect(answers.hasSuffix("c\u{1B}]11;rgb:0000/0000/0000\u{1B}\\\u{1B}[1;8R"))
    }

    /// The window's terminal reads text in runs. Without something where the question
    /// was, the bytes on its two sides would be one run there and two for a terminal
    /// that read everything: here the two halves of an `é`, which must stay halves.
    @Test func textOnTheTwoSidesOfAnAnsweredQuestionStaysApart() {
        let screen = screen()
        let bytes = [0xC3] + Array("\u{1B}[5n".utf8) + [0xA9]
        let (window, answers) = screen.read(bytes[...])

        #expect(window == [0xC3, 0x1B, 0x5C, 0xA9])
        #expect(answers == Array("\u{1B}[0n".utf8))
    }

    @Test func textGoesOnToTheWindowAsItIs() {
        let (window, answers) = read("plain \u{1B}[1mbold\u{1B}[0m\r\n", on: screen())

        #expect(window == "plain \u{1B}[1mbold\u{1B}[0m\r\n")
        #expect(answers.isEmpty)
    }

    @Test func questionThatArrivesInPartsIsAnsweredOnce() {
        let screen = screen()

        #expect(read("ab\u{1B}[6", on: screen) == ("ab", ""))
        #expect(read("n", on: screen) == (Self.kept, "\u{1B}[1;3R"))
    }

    // MARK: Sequences that are cut short

    /// SwiftTerm reads a command that `ESC` cuts short, and then the sequence the `ESC`
    /// starts. The window's terminal has to get both to do the same, so both go on to
    /// it and it answers. The next question is answered here again.
    @Test func commandThatIsCutShortGoesOnToTheWindowWithWhatCutIt() {
        let screen = screen()
        let text = "\u{1B}]11;?\u{1B}[5n"

        #expect(read(text, on: screen) == (text, ""))
        #expect(read("\u{1B}[5n", on: screen) == (Self.kept, "\u{1B}[0n"))
    }

    /// A command that `CAN` cancels is not read by any terminal (`SwiftTermParserTests`),
    /// and a control sequence with a `CAN` in it is read by both, so the window's
    /// terminal answers that one. Either goes on to the window as it is.
    @Test(arguments: ["\u{1B}]11;?\u{18}", "\u{1B}[5\u{18}n"])
    func sequenceWithACancelInItGoesOnToTheWindow(text: String) {
        let screen = screen()

        #expect(read(text, on: screen) == (text, ""))
        #expect(read("\u{1B}[m\u{1B}[5n", on: screen) == ("\u{1B}[m" + Self.kept, "\u{1B}[0n"))
    }

    // MARK: Answers no question was kept back for

    /// A program that turns size reports on gets one at once, and one with each new
    /// size. The window's terminal sends them, so the screen's are dropped.
    @Test func sizeReportsAreLeftToTheWindow() {
        let screen = screen()

        #expect(read("\u{1B}[?2048h", on: screen) == ("\u{1B}[?2048h", ""))

        screen.resize(cols: 120, rows: 40)

        #expect(read("\u{1B}[5n", on: screen) == (Self.kept, "\u{1B}[0n"))
    }

    /// The window's terminal says whether it has the keyboard focus when a program
    /// turns focus reports on.
    @Test func focusReportIsLeftToTheWindow() {
        #expect(read("\u{1B}[?1004h", on: screen()) == ("\u{1B}[?1004h", ""))
    }

    /// An image is not looked at for questions. It goes on to the window, whose
    /// terminal answers, and a question right behind it is answered here as always.
    @Test func imageQuestionIsLeftToTheWindow() {
        let image = "\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\"
        let (window, answers) = read(image + "\u{1B}[5n", on: screen())

        #expect(window == image + Self.kept)
        #expect(answers == "\u{1B}[0n")
    }

    // MARK: What the app shows

    @Test func textOfTheAppMovesTheCursorAsInTheWindow() {
        let screen = screen()

        screen.show(Array("message".utf8))

        #expect(read("\u{1B}[6n", on: screen) == (Self.kept, "\u{1B}[1;8R"))
    }

    @Test func textOfTheAppLeavesASequenceThatIsStillArrivingWhole() {
        let screen = screen()

        #expect(read("\u{1B}[6", on: screen) == ("", ""))

        screen.show(Array("x".utf8))

        #expect(read("n", on: screen) == (Self.kept, "\u{1B}[1;2R"))
    }

    // MARK: What the window knows

    @Test func sizeOfTheWindowIsAnswered() {
        let screen = screen()

        #expect(read("\u{1B}[18t", on: screen).answers == "\u{1B}[8;33;100t")

        screen.resize(cols: 120, rows: 40)

        #expect(screen.size == (120, 40))
        #expect(read("\u{1B}[18t", on: screen).answers == "\u{1B}[8;40;120t")
        #expect(read("\u{1B}[14t", on: screen).answers == "\u{1B}[4;1440;1920t")
    }

    @Test func newFactsChangeTheAnswers() {
        let screen = screen()
        var facts = Self.facts

        facts.background = Color(red8: 0xFF, green8: 0xFF, blue8: 0xFF)
        facts.cellWidth = 8
        facts.cellHeight = 18

        screen.apply(facts)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:ffff/ffff/ffff\u{1B}\\")
        #expect(read("\u{1B}[16t", on: screen).answers == "\u{1B}[6;18;8t")
    }

    /// The window answers with the color a program gave the cursor, or else the
    /// foreground color, and so does the screen, which reads what programs set as well.
    @Test func cursorColorIsTheOneAProgramSet() {
        let screen = screen()

        #expect(read("\u{1B}]12;?\u{07}", on: screen).answers == "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\")
        #expect(read("\u{1B}]12;#ff8800\u{07}\u{1B}]12;?\u{07}", on: screen).answers == "\u{1B}]12;rgb:ffff/8888/0000\u{1B}\\")
    }

    // MARK: The shell's end

    @Test func statusOfAProgramIsDroppedWithoutAnAnswer() {
        let screen = screen()

        _ = read("\u{1B}]7501;state=working:app=test\u{07}", on: screen)

        screen.clearProgramStatus()
        screen.shellExited()

        #expect(read("\u{1B}[5n", on: screen) == (Self.kept, "\u{1B}[0n"))
    }
}
