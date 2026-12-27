//
//  PhoneKeysTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import SwiftTerm
import Testing
import UIKit
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoTerminal

/// Keys and taps through the real view, in the Simulator, where the view's own way
/// of taking text decides what is written: modifiers that must not stay held, keys
/// that make no bytes, and a tap in a program that reads the mouse.
@MainActor
@Suite(.serialized)
struct PhoneKeysTests {
    private let played = PlayedShell()

    private var shell: any TabShelling {
        played.shell
    }

    private var written: String {
        played.client.written
    }

    /// `ctrl` and `option` on one character: neither is held for the next key.
    @Test func ctrlAndOptionOnOneCharacterLeaveNothingHeld() async throws {
        try await played.painted()

        shell.press(.character("c"), with: [.control, .option])
        #expect(await played.eventually { written == "\u{03}" })
        #expect(!shell.holdsControl)

        shell.type("x")
        #expect(await played.eventually { written == "\u{03}x" })

        // `option` alone is the escape before the character, once.
        shell.press(.character("b"), with: .option)
        shell.type("y")
        #expect(await played.eventually { written == "\u{03}x\u{1B}by" })
    }

    /// `ctrl` with a character that has no control character, as `ą` or a text that
    /// was composed: the view makes no bytes, and nothing is written, counted or put
    /// in doubt.
    @Test func ctrlWithACharacterThatHasNoneWritesNothing() async throws {
        var refused = 0

        played.session.onRefused = { refused += 1 }

        try await played.painted()

        let view = try #require(played.view)

        shell.holdsControl = true
        view.insertText("ą")
        await played.settle()

        #expect(played.writes.isEmpty)
        #expect(played.session.unconfirmed == nil)

        shell.holdsControl = true
        view.setMarkedText("n", selectedRange: NSRange(location: 1, length: 0))
        view.insertText("你")
        await played.settle()

        #expect(played.writes.isEmpty)
        #expect(played.session.unconfirmed == nil)

        // Nor while the attach takes no input.
        played.session.takesInput = false
        shell.holdsControl = true
        view.insertText("ą")
        await played.settle()

        #expect(refused == 0)

        // Without `ctrl` they are typed as they are.
        played.session.takesInput = true
        shell.holdsControl = false
        view.insertText("ą")
        #expect(await played.eventually { written == "ą" })
        #expect(played.session.unconfirmed == .keys)
    }

    /// A tap in a program that reads the mouse is reported in the terminal's own
    /// words, which is no typing: sent while the attach takes input and nothing is
    /// in doubt for it, dropped otherwise and not counted.
    @Test func aTapInAProgramThatReadsTheMouseIsNoTyping() async throws {
        var refused = 0

        played.session.onRefused = { refused += 1 }

        try await played.painted("\u{1B}[?1000h\u{1B}[?1006h")

        let view = try #require(played.view)

        #expect(view.forwardTap(at: CGPoint(x: 30, y: 30)))
        #expect(await played.eventually { written.hasPrefix("\u{1B}[<0;") && written.hasSuffix("m") })
        #expect(played.session.unconfirmed == nil)

        let before = written

        played.session.takesInput = false
        _ = view.forwardTap(at: CGPoint(x: 30, y: 30))
        await played.settle()

        #expect(written == before)
        #expect(refused == 0)
    }

    /// A key that types nothing is encoded as the program asked for it, as a hardware
    /// keyboard's is: plain bytes for a shell, escape codes for a program that asked
    /// for them under the Kitty keyboard protocol.
    @Test(arguments: [
        ("", "\u{1B}", "\t", "\u{1B}[Z", "\r", "\r"),
        ("\u{1B}[>1u", "\u{1B}[27u", "\t", "\u{1B}[9;2u", "\r", "\u{1B}[13;2u"),
        ("\u{1B}[>9u", "\u{1B}[27u", "\u{1B}[9u", "\u{1B}[9;2u", "\u{1B}[13u", "\u{1B}[13;2u"),
    ])
    func keysAreEncodedAsTheProgramAsked(asked: String, escape: String, tab: String, backTab: String, enter: String, shiftEnter: String) async throws {
        try await played.painted(asked)

        let keys: [(TerminalInput, KeyModifiers, String)] = [
            (.escape, [], escape), (.tab, [], tab), (.tab, .shift, backTab), (.enter, [], enter), (.enter, .shift, shiftEnter),
            (.delete, [], "\u{1B}[3~"), (.delete, .control, "\u{1B}[3;5~"), (.up, .option, "\u{1B}[1;3A"),
        ]

        var expected = ""

        for (key, modifiers, bytes) in keys {
            shell.press(key, with: modifiers)
            expected += bytes

            #expect(await played.eventually { written == expected }, "\(key) with \(modifiers.rawValue): \(Array(written.utf8.suffix(12)))")
        }
    }

    /// The view has no key row of the terminal library's, so the `ctrl` that counts
    /// for a key is the view's own: held, it counts for the next key that types
    /// nothing, and is used up by it. So is `option`, which is not left for the key
    /// after.
    @Test func aHeldCtrlCountsForAKeyThatTypesNothing() async throws {
        var used = 0

        shell.onHeldUsed = { used += 1 }

        try await played.painted()

        let view = try #require(played.view)

        #expect(view.inputAccessoryView == nil)

        shell.holdsControl = true
        shell.press(.delete, with: [])

        #expect(await played.eventually { written == "\u{1B}[3;5~" })
        #expect(!shell.holdsControl)
        #expect(used == 1)

        shell.press(.delete, with: [])
        #expect(await played.eventually { written == "\u{1B}[3;5~\u{1B}[3~" })

        shell.press(.up, with: .option)
        shell.type("x")
        #expect(await played.eventually { written == "\u{1B}[3;5~\u{1B}[3~\u{1B}[1;3Ax" })
    }

    /// A page key alone scrolls what the view shows of a shell's own screen and
    /// sends nothing, whether or not the attach takes input; to a program that has
    /// the whole screen it is sent, and with a modifier it is a key in either.
    @Test func aPageKeyScrollsAShellsScreenAndIsSentToAProgramWithTheWholeScreen() async throws {
        var refused = 0

        played.session.onRefused = { refused += 1 }

        try await played.painted()

        let view = try #require(played.view)

        played.client.emit(.shellPrinted(Array((1...120).map { "line \($0)\r\n" }.joined().utf8), read: 1))
        await played.settle()

        let bottom = view.scrollPosition

        shell.press(.pageUp, with: [])
        await played.settle()

        #expect(view.scrollPosition < bottom, "at \(view.scrollPosition) of \(bottom)")
        #expect(played.writes.isEmpty)
        #expect(played.session.unconfirmed == nil)

        played.session.takesInput = false
        shell.press(.pageDown, with: [])
        await played.settle()

        #expect(view.scrollPosition == bottom, "at \(view.scrollPosition) of \(bottom)")
        #expect(refused == 0)

        played.session.takesInput = true
        shell.press(.pageUp, with: .shift)
        #expect(await played.eventually { written == "\u{1B}[5;2~" })

        // A program takes the whole screen.
        played.client.emit(.shellPrinted(Array("\u{1B}[?1049h".utf8), read: 1))
        await played.settle()
        shell.press(.pageUp, with: [])
        #expect(await played.eventually { written == "\u{1B}[5;2~\u{1B}[5~" })

        played.session.takesInput = false
        shell.press(.pageDown, with: [])
        #expect(await played.eventually { refused == 1 })
    }

    /// A key of the row while the input system composes a word: the word is ended
    /// first and typed as far as it went, and the key follows it. So Backspace takes
    /// back the last of what was composed, and never what the program had before.
    @Test func aKeyEndsAWordThatIsBeingComposed() async throws {
        try await played.painted()

        let view = try #require(played.view)

        shell.type("abc")
        #expect(await played.eventually { written == "abc" })

        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        await played.settle()
        #expect(written == "abc")

        shell.press(.backspace, with: [])

        #expect(await played.eventually { written == "abcni\u{7F}" })
        #expect(view.markedTextRange == nil)
        await played.settle()
        #expect(written == "abcni\u{7F}")

        // Any other key follows the word as well.
        view.setMarkedText("ha", selectedRange: NSRange(location: 2, length: 0))
        shell.press(.tab, with: [])

        #expect(await played.eventually { written == "abcni\u{7F}ha\t" })
        #expect(view.markedTextRange == nil)
    }

    /// A character of the row follows a word that is being composed as every key
    /// does: a text as "/", and `ctrl` with a letter, which comes after the word and
    /// is not lost with it.
    @Test func aCharacterOfTheRowComesAfterAWordThatIsBeingComposed() async throws {
        try await played.painted()

        let view = try #require(played.view)

        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        shell.type("/")

        #expect(await played.eventually { written == "ni/" })
        #expect(view.markedTextRange == nil)

        view.setMarkedText("ha", selectedRange: NSRange(location: 2, length: 0))
        shell.press(.character("c"), with: .control)

        #expect(await played.eventually { written == "ni/ha\u{03}" })
        #expect(view.markedTextRange == nil)
        #expect(!shell.holdsControl)

        // With `ctrl` held in the view, the word is typed as it is and the key takes it.
        view.setMarkedText("wo", selectedRange: NSRange(location: 2, length: 0))
        shell.holdsControl = true
        shell.press(.character("d"), with: [])

        #expect(await played.eventually { written == "ni/ha\u{03}wo\u{04}" })
        #expect(!shell.holdsControl)
    }

    /// Escape in the row drops a word that is being composed and sends nothing
    /// more, as a person expects of an input method; the next Escape is the key.
    @Test func escapeDropsAWordThatIsBeingComposed() async throws {
        try await played.painted()

        let view = try #require(played.view)

        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        shell.press(.escape, with: [])
        await played.settle()

        #expect(played.writes.isEmpty)
        #expect(view.markedTextRange == nil)
        #expect(played.session.unconfirmed == nil)

        shell.press(.escape, with: [])
        #expect(await played.eventually { written == "\u{1B}" })

        // A held `ctrl` is not used up by the Escape that only dropped the word.
        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        shell.holdsControl = true
        shell.press(.escape, with: [])
        await played.settle()

        #expect(shell.holdsControl)
        #expect(written == "\u{1B}")
    }

    /// A message that is sent while the terminal itself composes a word: the word
    /// is typed first as far as it went, then the paste, then its Return.
    @Test func aMessageComesAfterAWordThatIsBeingComposed() async throws {
        try await played.painted()

        let view = try #require(played.view)

        view.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        shell.paste("ls")
        shell.press(.enter, with: [])

        #expect(await played.eventually { written == "nils\r" })
        #expect(view.markedTextRange == nil)
        #expect(played.writes.map { String(decoding: $0, as: UTF8.self) } == ["ni", "ls", "\r"])
    }

    /// The view's element has a name for whoever has the screen read out, and a
    /// program's bell is silent.
    @Test func theViewHasANameAndItsBellIsSilent() async throws {
        try await played.painted()

        let view = try #require(played.view)

        #expect(view.isAccessibilityElement)
        #expect(view.accessibilityLabel == "Terminal")

        // What was typed is in no value, as at a prompt for a password that shows
        // nothing: the input system holds it until Return, and the element must not
        // say it.
        view.insertText("hunter2")
        #expect(await played.eventually { written == "hunter2" })
        #expect(view.accessibilityValue == nil)
        #expect((view.value(forKey: "accessibilityValue") as? String) == nil)

        // Nothing corrects, completes or offers words in what is typed.
        #expect(view.autocorrectionType == .no)
        #expect(view.spellCheckingType == .no)
        #expect(view.inlinePredictionType == .no)
        #expect(!view.isSecureTextEntry)

        // Nothing to hear or feel in a test: it is called, and returns.
        view.bell(source: view)
    }

    /// A program chooses where its links lead, and they could start another app or a
    /// call.
    @Test(arguments: [
        ("https://zutto.example/a?b=c", true), ("HTTP://zutto.example", true),
        ("tel:112", false), ("shortcuts://run-shortcut?name=x", false), ("file:///etc/passwd", false),
        ("javascript:alert(1)", false), ("README.md:12", false), ("", false),
    ])
    func onlyLinksOfTheWebOpen(link: String, opens: Bool) {
        let view = PhoneTerminalView(size: CGSize(width: 300, height: 300), style: .standard, isDark: false)
        var opened: [URL] = []

        view.onLink = { opened.append($0) }
        view.requestOpenLink(source: view, request: TerminalLinkRequest(link: link, params: [:], isExplicit: true))

        #expect(opened == (opens ? [URL(string: link)] : []))
    }

    @Test func noProgramReadsThePhonesClipboard() {
        let view = PhoneTerminalView(size: CGSize(width: 300, height: 300), style: .standard, isDark: false)

        #expect(view.clipboardRead(source: view) == nil)
        #expect(view.clipboardRead(source: view, selection: "c") == nil)
    }
}

#endif
