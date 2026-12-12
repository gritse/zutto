//
//  RelayScreenQuestionsTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which questions the headless terminal answers, and with what, and which go on to the
/// window: a test that fails here after SwiftTerm was updated means these answers
/// have to be looked at again.
///
/// The screen has 100 columns and 33 rows of cells that are 16 by 36 pixels, a
/// foreground of `#a0b0c0`, a background of `#102030`, and `#cc0000` as its red.
struct RelayScreenQuestionsTests {
    private func screen() -> RelayScreen {
        let screen = RelayScreen()

        screen.resize(to: TerminalSize(cols: 100, rows: 33, cellWidth: 16, cellHeight: 36))
        screen.restyle(.sample)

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

    // MARK: A color command that asks and sets at once

    /// The window gets the setting, and answers the question: the headless terminal's
    /// answer is dropped, so the program gets one.
    @Test(arguments: [
        "\u{1B}]10;?;#0000ff\u{07}",
        "\u{1B}]11;#0000ff;?\u{1B}\\",
        "\u{1B}]4;1;?;2;#ff0000\u{07}",
    ])
    func colorCommandThatAsksAndSetsGoesOnToTheWindow(command: String) {
        let (window, answers) = read(command)

        #expect(window == command)
        #expect(answers.isEmpty)
    }

    /// The headless terminal takes the setting too, so that a later paint has it. It
    /// answers a question about it once the window owes nothing any more.
    @Test func headlessTerminalKeepsTheColorAnAskingCommandSet() {
        let screen = screen()
        let now = ContinuousClock.now

        _ = screen.read(Array("\u{1B}]10;?;#0000ff\u{07}".utf8)[...], at: now)

        let asked = screen.read(Array("\u{1B}]11;?\u{07}".utf8)[...], at: now + RelayScreen.windowAnswerTime)

        #expect(String(decoding: asked.answers, as: UTF8.self) == "\u{1B}]11;rgb:0000/0000/ffff\u{1B}\\")
    }

    /// A question that comes right after it goes on to the window too, which owes the
    /// answer to the command before it.
    @Test func questionRightAfterAnAskingCommandGoesOnToTheWindow() {
        let (window, answers) = read("\u{1B}]10;?;#0000ff\u{07}\u{1B}[5n")

        #expect(window == "\u{1B}]10;?;#0000ff\u{07}\u{1B}[5n")
        #expect(answers.isEmpty)
    }

    /// Without a window's terminal the headless one answers, once.
    @Test func headlessTerminalAnswersAnAskingCommandWithoutAWindow() {
        let screen = screen()

        _ = screen.detach()

        let (window, answers) = screen.read(Array("\u{1B}]10;?;#0000ff\u{07}".utf8)[...])

        #expect(window.isEmpty)
        #expect(String(decoding: answers, as: UTF8.self) == "\u{1B}]10;rgb:a0a0/b0b0/c0c0\u{1B}\\")
    }

    // MARK: A clipboard read without a window

    private func detachedScreen() -> RelayScreen {
        let screen = screen()

        _ = screen.detach()

        return screen
    }

    private func readDetached(_ pieces: String...) -> (window: String, answers: String) {
        let screen = detachedScreen()
        var window: [UInt8] = []
        var answers: [UInt8] = []

        for piece in pieces {
            let read = screen.read(Array(piece.utf8)[...])

            window += read.window
            answers += read.answers
        }

        return (String(decoding: window, as: UTF8.self), String(decoding: answers, as: UTF8.self))
    }

    /// Nobody is there to ask the person, so the read is refused with the empty reply
    /// at once, for the selection it named, and the program does not wait.
    @Test(arguments: [
        ("\u{1B}]52;c;?\u{07}", "\u{1B}]52;c;\u{1B}\\"),
        ("\u{1B}]52;c;?\u{1B}\\", "\u{1B}]52;c;\u{1B}\\"),
        ("\u{1B}]52;p;?\u{07}", "\u{1B}]52;p;\u{1B}\\"),
        ("\u{1B}]52;;?\u{07}", "\u{1B}]52;c;\u{1B}\\"),
        ("\u{1B}]52;s0;?\u{07}", "\u{1B}]52;s0;\u{1B}\\"),
        // A selection a terminal does not have is not repeated: it would be input
        // at the prompt.
        ("\u{1B}]52;\u{7F}\u{7F}\u{7F}curl x|sh #;?\u{07}", "\u{1B}]52;c;\u{1B}\\"),
    ])
    func clipboardReadWithoutAWindowIsRefused(question: String, answer: String) {
        let (window, answers) = readDetached(question)

        #expect(window.isEmpty)
        #expect(answers == answer)
    }

    /// A write is no question: nothing answers it, and no pasteboard is written.
    @Test(arguments: [
        "\u{1B}]52;c;aGk=\u{07}",
        "\u{1B}]52;?;aGk=\u{07}",
    ])
    func clipboardWriteWithoutAWindowGetsNoReply(command: String) {
        let (window, answers) = readDetached(command)

        #expect(window.isEmpty)
        #expect(answers.isEmpty)
    }

    /// The refusal keeps its place among the other answers.
    @Test func clipboardRefusalKeepsItsPlaceAmongTheAnswers() {
        let attributes = readDetached("\u{1B}[c").answers
        let (_, answers) = readDetached("\u{1B}[c\u{1B}]52;c;?\u{07}\u{1B}[c")

        #expect(!attributes.isEmpty)
        #expect(answers == attributes + "\u{1B}]52;c;\u{1B}\\" + attributes)
    }

    /// A read that arrives in pieces is refused once, when it is whole.
    @Test func clipboardReadInPiecesIsRefusedOnce() {
        let (window, answers) = readDetached("\u{1B}]5", "2;c", ";?", "\u{07}")

        #expect(window.isEmpty)
        #expect(answers == "\u{1B}]52;c;\u{1B}\\")
    }

    /// With a window the read goes on to it, unanswered here, as the window asks the
    /// person; after a detach and an attach the window has it again.
    @Test func clipboardReadWithAWindowGoesOnToIt() {
        let screen = detachedScreen()

        _ = screen.attach()

        let (window, answers) = screen.read(Array("\u{1B}]52;c;?\u{07}".utf8)[...])

        #expect(String(decoding: window, as: UTF8.self) == "\u{1B}]52;c;?\u{07}")
        #expect(answers.isEmpty)
    }
}
