//
//  RelayScreenTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The screen is tested against a real headless SwiftTerm terminal, as herdr-core tests
/// its relay against a real ghostty-vt one. Escape sequences are written with `\u{1B}`
/// for `ESC` and `\u{07}` for `BEL`.
struct RelayScreenTests {
    /// The colors of a window with a dark blue theme.
    private static let colors = WindowColors.sample

    /// 100 columns and 33 rows on a Retina display.
    private static let size = TerminalSize(cols: 100, rows: 33, cellWidth: 16, cellHeight: 36)

    /// What the window gets where a question was answered: `ST`, which does nothing.
    private static let kept = "\u{1B}\\"

    /// A screen that was told the window's size and colors.
    private func screen() -> RelayScreen {
        let screen = RelayScreen()

        screen.resize(to: Self.size)
        screen.restyle(Self.colors)

        return screen
    }

    /// When the first text is read.
    private let start = ContinuousClock.now

    /// - Parameter delay: How much later than the first text this one is read: long
    ///   enough after output the window may answer for the next question to be answered
    ///   here again.
    private func read(
        _ text: String,
        on screen: RelayScreen,
        after delay: Duration = .zero
    ) -> (window: String, answers: String) {
        let (window, answers) = screen.read(Array(text.utf8)[...], at: start + delay)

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
    /// it and it answers. A question after the window answered is answered here again.
    @Test func commandThatIsCutShortGoesOnToTheWindowWithWhatCutIt() {
        let screen = screen()
        let text = "\u{1B}]11;?\u{1B}[5n"

        #expect(read(text, on: screen) == (text, ""))
        #expect(read("\u{1B}[5n", on: screen, after: .seconds(2)) == (Self.kept, "\u{1B}[0n"))
    }

    /// A command that `CAN` cancels is not read by any terminal (`SwiftTermParserTests`),
    /// and a control sequence with a `CAN` in it is read by both, so the window's
    /// terminal answers that one. Either goes on to the window as it is.
    @Test(arguments: ["\u{1B}]11;?\u{18}", "\u{1B}[5\u{18}n"])
    func sequenceWithACancelInItGoesOnToTheWindow(text: String) {
        let screen = screen()

        #expect(read(text, on: screen) == (text, ""))
        #expect(read("\u{1B}[m\u{1B}[5n", on: screen, after: .seconds(2)) == ("\u{1B}[m" + Self.kept, "\u{1B}[0n"))
    }

    // MARK: Answers no question was kept back for

    /// A program that turns size reports on gets one at once, and one with each new
    /// size. The window's terminal sends them, so the screen's are dropped.
    @Test func sizeReportsAreLeftToTheWindow() {
        let screen = screen()

        #expect(read("\u{1B}[?2048h", on: screen) == ("\u{1B}[?2048h", ""))

        screen.resize(to: TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36))

        #expect(read("\u{1B}[5n", on: screen, after: .seconds(2)) == (Self.kept, "\u{1B}[0n"))
    }

    /// The window's terminal says whether it has the keyboard focus when a program
    /// turns focus reports on.
    @Test func focusReportIsLeftToTheWindow() {
        #expect(read("\u{1B}[?1004h", on: screen()) == ("\u{1B}[?1004h", ""))
    }

    /// An image is not looked at for questions. It goes on to the window, whose
    /// terminal answers, and so does a question right behind it, whose answer would
    /// otherwise come first.
    @Test func imageQuestionIsLeftToTheWindow() {
        let image = "\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\"
        let (window, answers) = read(image + "\u{1B}[5n", on: screen())

        #expect(window == image + "\u{1B}[5n")
        #expect(answers.isEmpty)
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

        screen.resize(to: TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36))

        #expect(screen.size == (120, 40))
        #expect(read("\u{1B}[18t", on: screen).answers == "\u{1B}[8;40;120t")
        #expect(read("\u{1B}[14t", on: screen).answers == "\u{1B}[4;1440;1920t")
    }

    @Test func sizeOfACellIsAnswered() {
        let screen = screen()

        #expect(read("\u{1B}[16t", on: screen).answers == "\u{1B}[6;36;16t")

        screen.resize(to: TerminalSize(cols: 100, rows: 33, cellWidth: 8, cellHeight: 18))

        #expect(read("\u{1B}[16t", on: screen).answers == "\u{1B}[6;18;8t")
    }

    @Test func colorsOfTheWindowAreAnswered() {
        let screen = screen()
        var colors = Self.colors

        colors.background = WindowColor(red8: 0xFF, green8: 0xFF, blue8: 0xFF)

        screen.restyle(colors)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:ffff/ffff/ffff\u{1B}\\")
        #expect(read("\u{1B}]4;1;?\u{07}", on: screen).answers == "\u{1B}]4;1;rgb:cccc/0000/0000\u{1B}\\")
    }

    /// The window's terminal takes its colors back each time it is styled, also with
    /// the colors it had before, and so the screen has to: a program had set another
    /// background meanwhile.
    @Test func stylingAgainTakesBackTheColorAProgramSet() {
        let screen = screen()

        _ = read("\u{1B}]11;#ff0000\u{07}", on: screen)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:ffff/0000/0000\u{1B}\\")

        screen.restyle(Self.colors)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:1010/2020/3030\u{1B}\\")
    }

    /// A window that connects to a session that ran without it does not know what
    /// the session was styled with. It says its colors and asks that they be taken
    /// only if they are other ones: the same again would take back what a program set.
    @Test func stylingIfChangedLeavesTheColorAProgramSetWhenTheColorsAreTheSame() {
        let screen = screen()

        _ = read("\u{1B}]11;#ff0000\u{07}", on: screen)

        screen.restyle(Self.colors, ifChanged: true)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:ffff/0000/0000\u{1B}\\")
    }

    @Test func stylingIfChangedTakesOtherColors() {
        let screen = screen()
        var colors = Self.colors

        colors.background = WindowColor(red8: 0xFF, green8: 0xFF, blue8: 0xFF)

        _ = read("\u{1B}]11;#ff0000\u{07}", on: screen)

        screen.restyle(colors, ifChanged: true)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:ffff/ffff/ffff\u{1B}\\")

        // They are the ones it was last told from here on.
        _ = read("\u{1B}]11;#00ff00\u{07}", on: screen)

        screen.restyle(colors, ifChanged: true)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:0000/ffff/0000\u{1B}\\")
    }

    /// A screen that was never styled takes the first colors it is told, however
    /// they are told.
    @Test func screenThatWasNeverStyledTakesColorsToldIfChanged() {
        let screen = RelayScreen()

        screen.restyle(Self.colors, ifChanged: true)

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:1010/2020/3030\u{1B}\\")
    }

    /// The window's terminal keeps the color a program set when only its size changes.
    @Test func newSizeLeavesTheColorAProgramSet() {
        let screen = screen()

        _ = read("\u{1B}]11;#ff0000\u{07}", on: screen)

        screen.resize(to: TerminalSize(cols: 100, rows: 33, cellWidth: 8, cellHeight: 18))

        #expect(read("\u{1B}]11;?\u{07}", on: screen).answers == "\u{1B}]11;rgb:ffff/0000/0000\u{1B}\\")
    }

    /// The window answers with the color a program gave the cursor, or else the
    /// foreground color, and so does the screen, which reads what programs set as well.
    @Test func cursorColorIsTheOneAProgramSet() {
        let screen = screen()

        #expect(read("\u{1B}]12;?\u{07}", on: screen).answers == "\u{1B}]12;rgb:a0a0/b0b0/c0c0\u{1B}\\")
        #expect(read("\u{1B}]12;#ff8800\u{07}\u{1B}]12;?\u{07}", on: screen).answers == "\u{1B}]12;rgb:ffff/8888/0000\u{1B}\\")
    }

    // MARK: What the screen learns from the output

    @Test func titleAProgramGaveIsKept() {
        let screen = screen()

        #expect(screen.title == nil)

        _ = read("\u{1B}]2;build\u{07}", on: screen)

        #expect(screen.title == "build")
    }

    @Test func statusAProgramReportedIsKeptUntilItIsDropped() {
        let screen = screen()

        _ = read("\u{1B}]7501;state=working:app=test\u{07}", on: screen)

        #expect(screen.programStatus.map(\.state) == [.working])

        screen.clearProgramStatus()

        #expect(screen.programStatus.isEmpty)
    }

    // MARK: Without a window's terminal

    /// What the window's terminal answers while there is one. Without one, the
    /// headless terminal's answer is the only one, and goes to the shell.
    @Test(arguments: [
        // A kitty graphics query.
        ("\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\", "\u{1B}_Gi=31;OK\u{1B}\\"),

        // A checksum of a part of the screen, DECRQCRA.
        ("\u{1B}[1;1;1;1;1;1*y", "\u{1B}P1!~"),

        // DECID, which is answered as device attributes are.
        ("\u{1B}Z", "\u{1B}[?65;"),

        // The kitty clipboard, which a headless terminal does not have.
        ("\u{1B}]5522;type=read;Lg==\u{1B}\\", "\u{1B}]5522;"),

        // Size reports, turned on: one comes at once.
        ("\u{1B}[?2048h", "\u{1B}[48;33;100;1188;1600t"),

        // Focus reports, turned on: nobody is looking.
        ("\u{1B}[?1004h", "\u{1B}[O"),
    ])
    func questionTheWindowAnswersIsAnsweredHereWithoutAWindowsTerminal(question: String, answer: String) {
        let attached = screen()
        let detached = screen()

        _ = detached.detach()

        #expect(read(question, on: attached) == (question, ""))

        let (window, answers) = read(question, on: detached)

        #expect(window.isEmpty)
        #expect(answers.hasPrefix(answer))
    }

    /// Every question is still answered once, and nothing is left for a window.
    @Test func questionsAreAnsweredAndNothingIsHandedOnWithoutAWindowsTerminal() {
        let screen = screen()

        _ = screen.detach()

        let (window, answers) = read("text \u{1B}[5n more \u{1B}[6n\u{1B}P+q7a7a7a\u{1B}\\", on: screen)

        #expect(window.isEmpty)
        #expect(answers == "\u{1B}[0n\u{1B}[1;12R")
    }

    /// With a window's terminal again, the answers that are the window's to give are
    /// dropped again, and the terminal counts as looked at.
    @Test func answersAreTheWindowsAgainOnceItsTerminalIsAttached() {
        let screen = screen()

        _ = screen.detach()
        _ = screen.attach()

        #expect(screen.hasWindow)
        #expect(read("\u{1B}[?1004h", on: screen) == ("\u{1B}[?1004h", ""))
        #expect(read("\u{1B}[5n", on: screen, after: .seconds(2)) == (Self.kept, "\u{1B}[0n"))
    }

    /// The window's terminal is closed before it gives up the keyboard, and a closed
    /// view sends nothing. So the headless terminal tells a program that listens that
    /// the focus is gone, once. That it is back, the next window's terminal tells.
    @Test func detachingTellsAProgramThatListensThatTheFocusIsGone() {
        let screen = screen()

        _ = read("\u{1B}[?1004h", on: screen)

        #expect(screen.detach() == Array("\u{1B}[O".utf8))
        #expect(read("x", on: screen) == ("", ""))

        _ = screen.attach()

        #expect(read("x", on: screen) == ("x", ""))
    }

    @Test func detachingTellsAProgramThatDoesNotListenNothing() {
        #expect(screen().detach().isEmpty)
    }

    /// A tab that was detached and whose window then goes is detached once: the
    /// program is not told a second time that the focus is gone.
    @Test func detachingAScreenThatHasNoWindowSaysNothing() {
        let screen = screen()

        _ = read("\u{1B}[?1004h", on: screen)

        #expect(screen.detach() == Array("\u{1B}[O".utf8))
        #expect(screen.detach().isEmpty)
    }

    /// What the app shows was never a question to answer.
    @Test func textOfTheAppIsNotAnsweredWithoutAWindowsTerminal() {
        let screen = screen()

        _ = screen.detach()
        screen.show(Array("\u{1B}[5n".utf8))

        #expect(read("x", on: screen) == ("", ""))
    }

    // MARK: The paint

    /// A fresh terminal that reads the paint, and then what the window gets, is where
    /// the screen is: the paint covers what was read before it, and nothing after.
    @Test func paintCoversWhatWasReadBeforeItAndNothingAfter() {
        let screen = screen()

        _ = read("before \u{1B}[31mred\u{1B}[0m\r\n", on: screen)

        let paint = screen.paint()
        let fresh = ViewlessTerminal.painted(with: paint, styledWith: Self.colors)
        let (window, _) = read("after", on: screen)

        #expect(paint.size == (100, 33))
        #expect(fresh.fingerprint == paint.fingerprint)

        fresh.feed(window)

        #expect(fresh.fingerprint == screen.paint().fingerprint)
        #expect(fresh.screen.contains("before"))
        #expect(fresh.screen.contains("after"))
    }

    /// A sequence that is still arriving was read by neither terminal, so the paint
    /// does not cut it: the rest arrives, and both read it whole.
    @Test func sequenceThatIsStillArrivingGoesOnWholeAfterThePaint() {
        let screen = screen()

        #expect(read("a\u{1B}]2;ti", on: screen) == ("a", ""))

        let fresh = ViewlessTerminal.painted(with: screen.paint(), styledWith: Self.colors)
        let (window, _) = read("tle\u{07}b", on: screen)

        #expect(window == "\u{1B}]2;title\u{07}b")

        fresh.feed(window)

        #expect(screen.title == "title")
        #expect(fresh.host.title == "title")
        #expect(fresh.fingerprint == screen.paint().fingerprint)
    }

    /// An image is handed on as it arrives, so both terminals are inside it when the
    /// paint comes. Both are taken out of it, and the rest of it is dropped for both, up
    /// to where it ends: it does not show as text.
    @Test func stringInTransitIsCutShortInBothTerminals() {
        let screen = screen()

        _ = read("text\u{1B}_Gi=1,f=24;AAAA", on: screen)

        let fresh = ViewlessTerminal.painted(with: screen.paint(), styledWith: Self.colors)
        let (window, _) = read("BBBB\u{1B}\\ after", on: screen)

        fresh.feed(window)

        #expect(window == "\u{1B}\\ after")
        #expect(fresh.fingerprint == screen.paint().fingerprint)
        #expect(!fresh.screen.contains("BBBB"))
    }

    /// After a sequence that was handed on unexamined, the next one goes on to the
    /// window whatever it is. The paint leaves the terminal between sequences, so
    /// the next question is asked here again.
    @Test func questionAfterThePaintIsAnsweredAlsoAfterAStringInTransit() {
        let unpainted = screen()
        let painted = screen()

        _ = read("\u{1B}_Gi=1,f=24;AAAA", on: unpainted)
        _ = read("\u{1B}_Gi=1,f=24;AAAA", on: painted)
        _ = painted.paint()

        #expect(read("\u{1B}[5n", on: unpainted) == ("\u{1B}[5n", ""))
        #expect(read("\u{1B}[5n", on: painted) == (Self.kept, "\u{1B}[0n"))
    }

    /// The first byte of an `é` is kept back until the second comes, so the paint
    /// between the two loses nothing: the window gets the whole character after it.
    @Test func halfACharacterOutlastsThePaint() {
        let screen = screen()

        _ = screen.read((Array("caf".utf8) + [0xC3])[...])

        let fresh = ViewlessTerminal.painted(with: screen.paint(), styledWith: Self.colors)
        let (window, _) = screen.read(([0xA9] + Array(" au lait".utf8))[...])

        fresh.feed(window)

        #expect(fresh.fingerprint == screen.paint().fingerprint)
        #expect(fresh.screen.contains("café au lait"))
    }

    /// The questions a paint asks the terminal are its own: nothing of them is an
    /// answer for the shell, and the title and the status stay what they were.
    @Test func paintLeavesNothingBehindForTheShell() {
        let screen = screen()

        _ = read("\u{1B}]2;build\u{07}", on: screen)
        _ = screen.paint()

        #expect(screen.title == "build")
        #expect(read("x", on: screen) == ("x", ""))
    }

    // MARK: Where the shell is

    /// The signal of a shell's script at a prompt, as it travels.
    private static let signal = String(decoding: PromptSignal.bytes, as: UTF8.self)

    /// The signal is a sequence of Zutto's own, with no value, which no terminal
    /// knows. The headless terminal hears it, once however often it came, and
    /// nothing of it shows, answers or stays. What the person's own setup reported
    /// of the folder, which a terminal resolves a printed path against, is what it
    /// was: the signal names no folder, and so takes none away.
    @Test func promptSignalIsHeardAndAFolderThePersonsSetupReportedStays() {
        let screen = screen()
        let reported = "file://host/tmp/a%20b"

        #expect(read("\u{1B}]7;\(reported)\u{07}", on: screen) == ("\u{1B}]7;\(reported)\u{07}", ""))
        #expect(screen.host.takeDirectoryReport())
        #expect(!screen.host.takeDirectoryReport())

        #expect(read("a" + Self.signal + Self.signal + "b", on: screen) == ("a" + Self.signal + Self.signal + "b", ""))
        #expect(screen.host.takeDirectoryReport())
        #expect(!screen.host.takeDirectoryReport())

        #expect(screen.terminal.hostCurrentDirectory == reported)
        #expect(screen.title == nil)

        let plain = self.screen()

        _ = read("\u{1B}]7;\(reported)\u{07}ab", on: plain)

        #expect(ViewlessTerminal(of: screen).differences(from: ViewlessTerminal(of: plain)).isEmpty)
    }

    /// A window's terminal reads the same bytes. One that takes the signal, as this
    /// build's does, and one that does not know it, as an older Zutto's, both show
    /// nothing of it and are left as they were. A paint is built from what the
    /// terminal keeps, so the signal is in none, and the folder the person's setup
    /// reported is in it as before.
    @Test func terminalThatDoesNotKnowThePromptSignalShowsNothingOfItAndAPaintHasNone() {
        let reported = "\u{1B}]7;file://host/tmp\u{07}"
        let older = ViewlessTerminal()
        let plain = ViewlessTerminal()

        #expect(older.feed(reported + "one" + Self.signal + "\u{1B}]2;\u{07}two\r\n" + Self.signal) == "")
        #expect(plain.feed(reported + "one\u{1B}]2;\u{07}two\r\n") == "")

        #expect(older.differences(from: plain).isEmpty)
        #expect(older.screen == plain.screen)
        #expect(older.terminal.hostCurrentDirectory == "file://host/tmp")

        let screen = screen()

        _ = read(reported + "one" + Self.signal + "two", on: screen)

        let paint = ViewlessTerminal(of: screen).paintText()

        #expect(!paint.contains("\(PromptSignal.code)"))
        #expect(paint.contains("file://host/tmp"))
    }

    // MARK: The shell's end

    @Test func endOfTheShellSendsNothing() {
        let screen = screen()

        _ = read("\u{1B}]7501;state=working:app=test\u{07}", on: screen)

        screen.shellExited()

        #expect(screen.programStatus.isEmpty)
        #expect(read("\u{1B}[5n", on: screen) == (Self.kept, "\u{1B}[0n"))
    }
}
